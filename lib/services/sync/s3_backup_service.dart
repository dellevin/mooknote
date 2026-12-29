import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:minio/minio.dart';
import 'package:uuid/uuid.dart';

import 's3_config_store.dart';

class S3BackupEntry {
  const S3BackupEntry(
      {required this.key, required this.size, required this.modified});
  final String key;
  final int size;
  final DateTime modified;
  String get name => key.split('/').last;
}

class S3BackupUploadResult {
  const S3BackupUploadResult({this.backups, this.cleanupWarning});

  final List<S3BackupEntry>? backups;
  final String? cleanupWarning;
}

/// 只负责对象传输；归档和数据库恢复继续使用 BackupService。
class S3BackupService {
  S3BackupService({Minio Function(S3Config)? clientFactory})
      : _clientFactory = clientFactory ?? _createClient;

  final Minio Function(S3Config) _clientFactory;
  bool _useListForIncExists = false;
  static const maxBackups = 5;
  static const maxBackupBytes = 2 * 1024 * 1024 * 1024;
  static final _filePattern = RegExp(
    r'^backup_\d{8}T\d{12}Z_[0-9a-f-]{36}\.zip$',
  );

  static Minio _createClient(S3Config config) {
    final uri = Uri.parse(config.endpoint);
    return Minio(
      endPoint: uri.host,
      port: uri.port,
      useSSL: uri.scheme == 'https',
      accessKey: config.accessKey,
      secretKey: config.secretKey,
      region: config.signingRegion,
      pathStyle: config.pathStyle,
    );
  }

  static String newBackupKey(S3Config config) =>
      '${config.normalizedPrefix}${backupFileName(DateTime.now().toUtc(), const Uuid().v4())}';

  static String backupFileName(DateTime time, String id) {
    String two(int value) => value.toString().padLeft(2, '0');
    String three(int value) => value.toString().padLeft(3, '0');
    final stamp = '${time.year.toString().padLeft(4, '0')}'
        '${two(time.month)}${two(time.day)}T'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}'
        '${three(time.millisecond)}${three(time.microsecond)}Z';
    return 'backup_${stamp}_$id.zip';
  }

  static bool isBackupKey(S3Config config, String key) {
    if (!key.startsWith(config.normalizedPrefix)) return false;
    return _filePattern.hasMatch(key.substring(config.normalizedPrefix.length));
  }

  void _checkKey(S3Config config, String key) {
    if (!isBackupKey(config, key)) {
      throw const S3BackupException('只能操作当前目录内由 S3 备份创建的文件');
    }
  }

  Future<T> _request<T>(
    S3Config config,
    Future<T> Function(Minio) action, {
    Duration timeout = const Duration(seconds: 60),
  }) async {
    config.validate();
    final connections = _S3Connections();
    try {
      return await HttpOverrides.runWithHttpOverrides(
        () => action(_clientFactory(config)).timeout(timeout),
        connections,
      );
    } catch (error, stack) {
      final mapped = describeError(error);
      if (error is! S3BackupException && !mapped.notFound) {
        debugPrint('[S3] 请求异常: ${_errorSignature(error)}');
        debugPrintStack(stackTrace: stack, label: '[S3] 请求调用栈', maxFrames: 12);
      }
      throw mapped;
    } finally {
      // SDK 没有公开 close/cancel；关闭本次操作实际创建的连接，超时后不继续传输。
      connections.close();
    }
  }

  Future<void> testConnection(S3Config config) =>
      _request(config, (client) async {
        await client.listObjectsV2Query(
          config.bucket,
          config.normalizedPrefix,
          null,
          '',
          1,
          null,
        );
      });

  Future<List<S3BackupEntry>> listBackups(S3Config config) =>
      _request(config, (client) async {
        final entries = <S3BackupEntry>[];
        final tokens = <String>{};
        String? token;
        do {
          final page = await client.listObjectsV2Query(
            config.bucket,
            config.normalizedPrefix,
            token,
            '',
            1000,
            null,
          );
          for (final object in page.contents ?? []) {
            final key = object.key;
            if (key != null &&
                isBackupKey(config, key) &&
                object.size != null &&
                object.lastModified != null) {
              entries.add(S3BackupEntry(
                key: key,
                size: object.size!,
                modified: object.lastModified!,
              ));
            }
          }
          if (page.isTruncated != true) break;
          token = page.nextContinuationToken;
          if (token == null || token.isEmpty || !tokens.add(token)) {
            throw const S3BackupException('存储服务返回了无效的分页结果，请检查 S3 兼容性');
          }
        } while (true);
        entries.sort((a, b) => b.modified.compareTo(a.modified));
        return entries;
      });

  Future<void> upload(
    S3Config config,
    File file,
    String key, {
    void Function(int sent, int total)? onProgress,
  }) async {
    _checkKey(config, key);
    final size = await file.length();
    if (size <= 0 || size > maxBackupBytes) {
      throw const S3BackupException('首版支持大于 0 且不超过 2 GB 的备份文件');
    }
    await _request(config, (client) async {
      await client.putObject(
        config.bucket,
        key,
        file.openRead().map((chunk) => Uint8List.fromList(chunk)),
        size: size,
        chunkSize: 8 * 1024 * 1024,
        metadata: {'Content-Type': 'application/zip'},
        onProgress: (sent) => onProgress?.call(sent, size),
      );
    }, timeout: const Duration(minutes: 30));
  }

  /// 先完成上传，再清理旧版本；清理失败不影响已上传的新备份。
  Future<S3BackupUploadResult> uploadAndPrune(
    S3Config config,
    File file,
    String key, {
    void Function(int sent, int total)? onProgress,
  }) async {
    await upload(config, file, key, onProgress: onProgress);
    try {
      final entries = await listBackups(config);
      // 未能确认新文件已出现在列表中时，不删除任何已有备份。
      if (!entries.any((entry) => entry.key == key)) {
        throw const S3BackupException('云端文件已变化，请刷新备份列表后重试');
      }
      final older = entries.where((entry) => entry.key != key).toList()
        ..sort((a, b) {
          final order = b.modified.compareTo(a.modified);
          return order != 0 ? order : b.key.compareTo(a.key);
        });
      // 始终保留刚上传的文件，其余保留最新四份；从最旧的开始删。
      for (final entry in older.skip(maxBackups - 1).toList().reversed) {
        await delete(config, entry.key);
      }
      return S3BackupUploadResult(backups: [
        entries.firstWhere((entry) => entry.key == key),
        ...older.take(maxBackups - 1),
      ]);
    } catch (_) {
      return const S3BackupUploadResult(
          cleanupWarning: '新备份已上传，但旧备份清理失败，请检查读取和删除权限或网络后重试');
    }
  }

  Future<void> download(
    S3Config config,
    S3BackupEntry entry,
    File target, {
    void Function(int received, int total)? onProgress,
  }) async {
    _checkKey(config, entry.key);
    if (entry.size <= 0 || entry.size > maxBackupBytes) {
      throw const S3BackupException('首版支持大于 0 且不超过 2 GB 的备份文件');
    }
    // 调用者提供新建临时目录中的路径，不覆盖现有文件。
    if (await target.exists()) throw const S3BackupException('下载目标已存在，请重试');
    try {
      await _request(config, (client) async {
        final stream = await client.getObject(config.bucket, entry.key);
        if (stream.contentLength != null &&
            stream.contentLength != entry.size) {
          throw const S3BackupException('云端文件已变化，请刷新备份列表后重试');
        }
        final sink = target.openWrite();
        var received = 0;
        try {
          await sink.addStream(
              stream.timeout(const Duration(seconds: 60)).map((chunk) {
            received += chunk.length;
            if (received > entry.size) {
              throw const S3BackupException('云端文件大小不符，已停止下载');
            }
            onProgress?.call(received, entry.size);
            return chunk;
          }));
          await sink.flush();
        } finally {
          await sink.close();
        }
        if (received != entry.size) {
          throw const S3BackupException('备份下载不完整，请重试');
        }
      }, timeout: const Duration(minutes: 30));
    } catch (_) {
      if (await target.exists()) await target.delete();
      rethrow;
    }
  }

  Future<void> delete(S3Config config, String key) {
    _checkKey(config, key);
    return _request(
        config, (client) => client.removeObject(config.bucket, key));
  }

  String _incKey(S3Config config, String relative) {
    if (relative.contains('..') ||
        relative.startsWith('/') ||
        relative.contains('\\') ||
        !RegExp(r'^[A-Za-z0-9._/-]+$').hasMatch(relative)) {
      throw const S3BackupException('无效的增量同步对象名称');
    }
    return '${config.normalizedPrefix}inc2/$relative';
  }

  Future<Uint8List?> getIncObject(S3Config config, String relative) async {
    final key = _incKey(config, relative);
    try {
      return await _request(config, (client) async {
        final stream = await client.getObject(config.bucket, key);
        final builder = await stream.fold<BytesBuilder>(
          BytesBuilder(),
          (bytes, chunk) {
            if (bytes.length + chunk.length > 256 * 1024 * 1024) {
              throw const S3BackupException('增量对象超过 256 MB 安全限制');
            }
            bytes.add(chunk);
            return bytes;
          },
        );
        return builder.takeBytes();
      }, timeout: const Duration(minutes: 5));
    } on S3BackupException catch (error) {
      if (error.notFound) return null;
      rethrow;
    }
  }

  Future<void> putIncObject(S3Config config, String relative, Uint8List bytes,
      String contentType) async {
    if (bytes.isEmpty || bytes.length > 256 * 1024 * 1024) {
      throw const S3BackupException('增量对象大小无效');
    }
    final key = _incKey(config, relative);
    await _request(config, (client) async {
      await client.putObject(
        config.bucket,
        key,
        Stream.value(bytes),
        size: bytes.length,
        metadata: {'Content-Type': contentType},
      );
    }, timeout: const Duration(minutes: 5));
  }

  Future<bool> incObjectExists(S3Config config, String relative) async {
    final key = _incKey(config, relative);
    if (_useListForIncExists) return _incObjectExistsByList(config, key);
    try {
      return await _request(config, (client) async {
        await client.statObject(config.bucket, key, retrieveAcls: false);
        return true;
      });
    } on S3BackupException catch (error) {
      if (error.notFound) return false;
      if (!error.accessDenied) rethrow;
      // 部分兼容服务拒绝 HEAD；改用 LIST 精确前缀，后续本次同步都走 LIST。
      _useListForIncExists = true;
      debugPrint('[S3] HEAD 被拒绝，改用 LIST 判断增量对象是否存在');
      return _incObjectExistsByList(config, key);
    }
  }

  Future<bool> _incObjectExistsByList(S3Config config, String key) async {
    final page = await _request(
        config,
        (client) => client.listObjectsV2Query(
              config.bucket,
              key,
              null,
              '',
              100,
              null,
            ));
    return (page.contents ?? []).any((object) => object.key == key);
  }

  Future<List<String>> listIncDeltaNames(S3Config config) async {
    const prefix = 'delta/';
    final names = <String>{};
    String? token;
    do {
      final continuation = token;
      final page = await _request(
          config,
          (client) => client.listObjectsV2Query(
                config.bucket,
                _incKey(config, prefix),
                continuation,
                '',
                1000,
                null,
              ));
      for (final object in page.contents ?? []) {
        final key = object.key;
        if (key == null) continue;
        final name = key.substring(_incKey(config, prefix).length);
        if (RegExp(r'^[A-Za-z0-9._-]+\.json$').hasMatch(name)) names.add(name);
      }
      if (page.isTruncated != true) break;
      token = page.nextContinuationToken;
      if (token == null || token.isEmpty) {
        throw const S3BackupException('存储服务返回了无效的分页结果，请检查 S3 兼容性');
      }
    } while (true);
    return names.toList()..sort();
  }

  Future<void> deleteIncDelta(S3Config config, String name) async {
    final key = _incKey(config, 'delta/$name');
    try {
      await _request(
          config, (client) => client.removeObject(config.bucket, key));
    } on S3BackupException catch (error) {
      if (!error.notFound) rethrow;
    }
  }

  /// 只记录异常类型、HTTP 状态和 S3 错误码，不记录响应正文、地址或凭据。
  static String _errorSignature(Object error) {
    if (error is MinioS3Error) {
      return 'MinioS3Error(status=${error.response?.statusCode}, '
          'code=${error.error?.code})';
    }
    return error.runtimeType.toString();
  }

  /// 不显示服务端原始错误（可能包含签名、凭据或请求地址）。
  static S3BackupException describeError(Object error) {
    if (error is S3BackupException) return error;
    if (error is TimeoutException) {
      return const S3BackupException('请求超时，请检查网络后重试');
    }
    if (error is HandshakeException || error is TlsException) {
      return const S3BackupException('HTTPS 证书验证失败，请检查服务地址和证书');
    }
    if (error is SocketException) {
      return const S3BackupException('无法连接存储服务，请检查网络和服务地址');
    }
    if (error is FileSystemException) {
      return const S3BackupException('无法读写本地备份文件，请检查可用空间');
    }
    if (error is MinioS3Error) {
      switch (error.error?.code) {
        case 'AccessDenied':
        case 'InvalidAccessKeyId':
        case 'ExpiredToken':
          return const S3BackupException('访问被拒绝，请检查密钥及当前操作权限',
              accessDenied: true);
        case 'SignatureDoesNotMatch':
        case 'AuthorizationHeaderMalformed':
        case 'RequestTimeTooSkewed':
        case 'PermanentRedirect':
          return const S3BackupException('认证失败，请检查密钥、区域、服务地址和设备时间');
        case 'NoSuchBucket':
          return const S3BackupException('存储桶不存在，请检查桶名和服务地址');
        case 'NoSuchKey':
        case 'NotFound':
        case 'Not Found':
          return const S3BackupException('备份已不存在，请刷新列表', notFound: true);
      }
      // HEAD 请求没有响应体，部分兼容服务的 404 也不带可解析的 S3 错误码。
      final status = error.response?.statusCode;
      if (status == 404) {
        return const S3BackupException('备份已不存在，请刷新列表', notFound: true);
      }
      if (status == 401 || status == 403) {
        return const S3BackupException('访问被拒绝，请检查密钥及当前操作权限',
            accessDenied: true);
      }
    }
    return const S3BackupException('S3 操作失败，请检查配置、权限及服务兼容性');
  }
}

class _S3Connections extends HttpOverrides {
  final _clients = <HttpClient>[];
  bool _closed = false;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    if (_closed) throw const S3BackupException('请求超时，请检查网络后重试');
    final client = super.createHttpClient(context)
      ..connectionTimeout = const Duration(seconds: 30);
    _clients.add(client);
    return client;
  }

  void close() {
    _closed = true;
    for (final client in _clients) {
      client.close(force: true);
    }
  }
}
