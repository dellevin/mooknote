import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/database_helper.dart';
import '../l10n/app_strings.dart';
import '../utils/excel_exporter.dart';
import '../utils/image_path_helper.dart';
import '../utils/server_config.dart';
import '../utils/user_prefs.dart';

/// 在线带图导出各阶段（UI 据此展示进度文案）
enum ServerExportStage { packing, uploading, queued, processing, downloading }

typedef ServerExportProgress = void Function(
  ServerExportStage stage, {
  int percent,
  int position,
  int processed,
  int total,
  int bytes,
  String phase,
});

class ServerExportEstimate {
  final int records;
  final int images;
  final int imageBytes;

  const ServerExportEstimate({
    required this.records,
    required this.images,
    required this.imageBytes,
  });

  bool get isLarge => images >= 1000 || imageBytes >= 200 * 1024 * 1024;
}

class ServerExportException implements Exception {
  final String message;
  ServerExportException(this.message);
  @override
  String toString() => message;
}

/// 在线带图 Excel 导出：
/// 本地打"数据库 + 该类型图片"精简包 → 上传 → 服务器双 Token 鉴权排队生成 → 轮询 → 下载结果
class ServerExportService {
  /// 导出类型 → 服务端/图片目录标识
  static const typeDirs = {
    'movies': 'movies',
    'books': 'books',
    'games': 'games',
    'notes': 'notes',
  };

  static const _uploadTimeout = Duration(minutes: 10);
  static const _pollTimeout = Duration(minutes: 8);
  static const _pollInterval = Duration(seconds: 2);
  static const _downloadTimeout = Duration(minutes: 5);

  static Future<ServerExportEstimate> estimate(String type) async {
    final inputs = await _collectExportInputs(type);
    return ServerExportEstimate(
      records: inputs.records,
      images: inputs.imagePaths.length,
      imageBytes: inputs.bytes,
    );
  }

  @visibleForTesting
  static Future<String> packArchiveForTest({
    required String dbPath,
    required List<String> imagePaths,
    required String tempDirPath,
    required void Function(int processed, int total, int bytes) onProgress,
  }) {
    return _packZipInIsolate(
      _PackParams(
        dbPath: dbPath,
        imagePaths: imagePaths,
        tempDirPath: tempDirPath,
      ),
      onProgress: onProgress,
    );
  }

  static Future<({int records, List<String> imagePaths, int bytes})>
      _collectExportInputs(String type) async {
    final table = typeDirs[type];
    if (table == null) {
      throw ServerExportException('不支持的导出类型'.tr);
    }
    final db = await DatabaseHelper.instance.database;
    final countRows = await db.rawQuery(
      'SELECT COUNT(*) AS count FROM $table WHERE is_deleted = 0',
    );
    final records = (countRows.first['count'] as num?)?.toInt() ?? 0;
    final rawPaths = <String>[];
    switch (type) {
      case 'movies':
        final rows = await db.query(
          'movies',
          columns: ['poster_path'],
          where: 'is_deleted = 0',
        );
        rawPaths.addAll(rows
            .map((row) => row['poster_path'] as String?)
            .whereType<String>());
      case 'books':
        final rows = await db.query(
          'books',
          columns: ['cover_path'],
          where: 'is_deleted = 0',
        );
        rawPaths.addAll(rows
            .map((row) => row['cover_path'] as String?)
            .whereType<String>());
      case 'games':
        final rows = await db.query(
          'games',
          columns: ['cover_path'],
          where: 'is_deleted = 0',
        );
        rawPaths.addAll(rows
            .map((row) => row['cover_path'] as String?)
            .whereType<String>());
      case 'notes':
        final rows = await db.query(
          'notes',
          columns: ['images'],
          where: 'is_deleted = 0',
        );
        for (final row in rows) {
          try {
            final images = jsonDecode((row['images'] as String?) ?? '[]');
            if (images is List && images.isNotEmpty && images.first is String) {
              rawPaths.add(images.first as String);
            }
          } catch (_) {}
        }
    }

    final appDir = await ImagePathHelper.getAppDir();
    final seen = <String>{};
    final imagePaths = <String>[];
    var bytes = 0;
    for (final raw in rawPaths) {
      if (raw.trim().isEmpty) continue;
      final normalized = raw.replaceAll('\\', '/');
      final absolute = p.isAbsolute(normalized)
          ? p.normalize(normalized)
          : p.normalize(p.join(appDir, normalized));
      final key = Platform.isWindows ? absolute.toLowerCase() : absolute;
      if (!seen.add(key)) continue;
      final file = File(absolute);
      try {
        final stat = await file.stat();
        if (stat.type != FileSystemEntityType.file) continue;
        imagePaths.add(absolute);
        bytes += stat.size;
      } catch (_) {}
    }
    return (records: records, imagePaths: imagePaths, bytes: bytes);
  }

  /// 执行完整流程，成功返回下载好的 xlsx 文件
  static Future<File> export({
    required String type,
    bool withReviews = false,
    required ServerExportProgress onProgress,
  }) async {
    final prefs = UserPrefs();
    final movieToken = prefs.movieSearchToken.trim();
    final bookToken = prefs.bookSearchToken.trim();
    final deviceId = prefs.deviceId.trim();
    if (movieToken.isEmpty || bookToken.isEmpty) {
      throw ServerExportException('需要先在增强搜索设置中填写影视和书籍 Token'.tr);
    }
    if (deviceId.isEmpty) {
      throw ServerExportException('设备信息未就绪，请稍后重试'.tr);
    }
    if (!typeDirs.containsKey(type)) {
      throw ServerExportException('不支持的导出类型'.tr);
    }

    // ① 打包（先把 WAL 合并进主库文件，保证 zip 里的 db 是完整数据）
    final inputs = await _collectExportInputs(type);
    onProgress(
      ServerExportStage.packing,
      processed: 0,
      total: inputs.imagePaths.length,
      bytes: inputs.bytes,
    );
    final db = await DatabaseHelper.instance.database;
    await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    final dbPath = await DatabaseHelper.instance.databasePath;
    if (dbPath == null || !File(dbPath).existsSync()) {
      throw ServerExportException('数据库文件不存在'.tr);
    }

    final tempDir = await getTemporaryDirectory();
    final zipPath = await _packZipInIsolate(
      _PackParams(
        dbPath: dbPath,
        imagePaths: inputs.imagePaths,
        tempDirPath: tempDir.path,
      ),
      onProgress: (processed, total, bytes) => onProgress(
        ServerExportStage.packing,
        processed: processed,
        total: total,
        bytes: bytes,
      ),
    );

    final client = http.Client();
    try {
      // ② 上传（带进度）
      final taskId = await _upload(
        client: client,
        zipPath: zipPath,
        deviceId: deviceId,
        movieToken: movieToken,
        bookToken: bookToken,
        type: type,
        withReviews: withReviews,
        onProgress: onProgress,
      );

      // ③ 轮询任务状态
      await _waitDone(
        client: client,
        taskId: taskId,
        deviceId: deviceId,
        onProgress: onProgress,
      );

      // ④ 下载结果
      onProgress(ServerExportStage.downloading);
      return await _download(
          client: client, taskId: taskId, deviceId: deviceId, type: type);
    } finally {
      client.close();
      try {
        File(zipPath).deleteSync();
      } catch (_) {}
    }
  }

  static Future<String> _upload({
    required http.Client client,
    required String zipPath,
    required String deviceId,
    required String movieToken,
    required String bookToken,
    required String type,
    required bool withReviews,
    required ServerExportProgress onProgress,
  }) async {
    final uri = Uri.parse('${ServerConfig.apiBase}/export/excel');
    final request = http.MultipartRequest('POST', uri)
      ..fields['device_hash'] = deviceId
      ..fields['movie_token'] = movieToken
      ..fields['book_token'] = bookToken
      ..fields['type'] = type
      ..fields['lang'] = AppStrings.isEnglish ? 'en' : 'zh'
      ..fields['with_reviews'] = withReviews ? '1' : '0'
      ..files.add(await http.MultipartFile.fromPath('file', zipPath));

    // 直接交给 package:http 发送 MultipartRequest。不要手动转接到
    // StreamedRequest：部分 Android 定制系统会在请求体已发送完后卡住流关闭，
    // 表现为服务端已处理完成，但客户端一直停在“上传 100%”。
    onProgress(ServerExportStage.uploading);
    final http.StreamedResponse response;
    try {
      response = await client.send(request).timeout(_uploadTimeout);
    } on TimeoutException {
      throw ServerExportException('上传超时，请检查网络后重试'.tr);
    } catch (_) {
      throw ServerExportException('网络连接失败，请检查网络后重试'.tr);
    }
    final body = await http.Response.fromStream(response);
    final json = _parseJson(utf8.decode(body.bodyBytes));
    if (json['code'] == 0 && json['data'] is Map) {
      final taskId = (json['data']['task_id'] ?? '').toString();
      if (taskId.isNotEmpty) return taskId;
    }
    throw ServerExportException(
      (json['message'] ?? '上传失败（HTTP ${response.statusCode}）').toString(),
    );
  }

  static Future<void> _waitDone({
    required http.Client client,
    required String taskId,
    required String deviceId,
    required ServerExportProgress onProgress,
  }) async {
    final deadline = DateTime.now().add(_pollTimeout);
    final uri =
        Uri.parse('${ServerConfig.apiBase}/export/excel/status').replace(
      queryParameters: {'task_id': taskId, 'device_hash': deviceId},
    );
    while (DateTime.now().isBefore(deadline)) {
      await Future.delayed(_pollInterval);
      try {
        final resp = await client.get(uri).timeout(const Duration(seconds: 15));
        final json = _parseJson(utf8.decode(resp.bodyBytes));
        if (json['code'] == 0 && json['data'] is Map) {
          final data = json['data'];
          final status = (data['status'] ?? '').toString();
          switch (status) {
            case 'done':
              return;
            case 'failed':
              throw ServerExportException(
                (data['error'] ?? '服务器处理失败'.tr).toString(),
              );
            case 'queued':
              onProgress(ServerExportStage.queued,
                  position: (data['position'] as num?)?.toInt() ?? 0);
            default:
              onProgress(
                ServerExportStage.processing,
                percent: (data['progress'] as num?)?.toInt() ?? 0,
                processed: (data['processed'] as num?)?.toInt() ?? 0,
                total: (data['total'] as num?)?.toInt() ?? 0,
                phase: (data['phase'] ?? '').toString(),
              );
          }
        }
      } on ServerExportException {
        rethrow;
      } catch (_) {
        // 网络抖动：截止时间前继续轮询
      }
    }
    throw ServerExportException('服务器处理超时，请稍后重试'.tr);
  }

  static Future<File> _download({
    required http.Client client,
    required String taskId,
    required String deviceId,
    required String type,
  }) async {
    final uri =
        Uri.parse('${ServerConfig.apiBase}/export/excel/download').replace(
      queryParameters: {'task_id': taskId, 'device_hash': deviceId},
    );
    final resp = await client.get(uri).timeout(_downloadTimeout);
    if (resp.statusCode != 200) {
      String message = '下载失败（HTTP ${resp.statusCode}）';
      try {
        final json = jsonDecode(utf8.decode(resp.bodyBytes));
        if (json is Map && json['message'] != null) {
          message = json['message'].toString();
        }
      } catch (_) {}
      throw ServerExportException(message);
    }
    final dir = await ExcelExporter.exportDirectory();
    final file =
        File(p.join(dir.path, 'mooknote_${type}_export_${_timestamp()}.xlsx'));
    await file.writeAsBytes(resp.bodyBytes);
    return file;
  }

  static Map<String, dynamic> _parseJson(String body) {
    try {
      final json = jsonDecode(body);
      if (json is Map<String, dynamic>) return json;
    } catch (_) {}
    return {'code': -1, 'message': '服务器响应异常'};
  }

  static String _timestamp() {
    final d = DateTime.now();
    return '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}_'
        '${d.hour.toString().padLeft(2, '0')}${d.minute.toString().padLeft(2, '0')}';
  }
}

class _PackParams {
  final String dbPath;
  final List<String> imagePaths;
  final String tempDirPath;
  _PackParams(
      {required this.dbPath,
      required this.imagePaths,
      required this.tempDirPath});
}

Future<String> _packZipInIsolate(
  _PackParams params, {
  required void Function(int processed, int total, int bytes) onProgress,
}) async {
  final port = ReceivePort();
  await Isolate.spawn(_packZipWorker, [
    port.sendPort,
    params.dbPath,
    params.imagePaths,
    params.tempDirPath,
  ]);
  await for (final message in port) {
    if (message is! List || message.isEmpty) continue;
    switch (message.first) {
      case 'progress':
        onProgress(message[1] as int, message[2] as int, message[3] as int);
      case 'done':
        port.close();
        return message[1] as String;
      case 'error':
        port.close();
        throw ServerExportException(message[1].toString());
    }
  }
  throw ServerExportException('打包失败'.tr);
}

void _packZipWorker(List<Object?> args) {
  final port = args[0] as SendPort;
  final params = _PackParams(
    dbPath: args[1] as String,
    imagePaths: (args[2] as List).cast<String>(),
    tempDirPath: args[3] as String,
  );
  try {
    final zipPath = _packZip(
      params,
      onProgress: (processed, total, bytes) =>
          port.send(['progress', processed, total, bytes]),
    );
    port.send(['done', zipPath]);
  } catch (error) {
    port.send(['error', error.toString()]);
  }
}

/// isolate 内执行：db + 图片打成 zip
/// 布局与服务端解包约定一致：mooknote.db + images/<相对路径>
String _packZip(
  _PackParams params, {
  void Function(int processed, int total, int bytes)? onProgress,
}) {
  final unique = DateTime.now().microsecondsSinceEpoch;
  final zipPath =
      p.join(params.tempDirPath, 'mooknote_backup_temp_export_$unique.zip');
  final encoder = ZipFileEncoder();
  encoder.create(zipPath);
  try {
    encoder.addFile(File(params.dbPath), 'mooknote.db');
    final total = params.imagePaths.length;
    final progressStep = total < 100 ? 1 : (total / 100).ceil();
    var processedBytes = 0;
    for (var index = 0; index < total; index++) {
      final imagePath = params.imagePaths[index];
      final file = File(imagePath);
      if (file.existsSync()) {
        final normalized = imagePath.replaceAll('\\', '/');
        final pathIndex = normalized.indexOf('/images/');
        final relative = pathIndex >= 0
            ? normalized.substring(pathIndex + 8)
            : p.basename(imagePath);
        encoder.addFile(file, 'images/$relative');
        try {
          processedBytes += file.lengthSync();
        } catch (_) {}
      }
      final processed = index + 1;
      if (processed == total || processed % progressStep == 0) {
        onProgress?.call(processed, total, processedBytes);
      }
    }
    encoder.close();
    return zipPath;
  } catch (e) {
    encoder.close();
    try {
      File(zipPath).deleteSync();
    } catch (_) {}
    rethrow;
  }
}
