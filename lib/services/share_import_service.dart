import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/data_models.dart';
import '../utils/image_path_helper.dart';
import '../utils/server_config.dart';
import 'cloud/cloud_image_upload.dart';

class ShareImportException implements Exception {
  final String message;

  const ShareImportException(this.message);

  @override
  String toString() => message;
}

class SharedSnapshot {
  final String shareId;
  final Uri shareUri;
  final String mediaType;
  final Map<String, dynamic> payload;
  final Uri? coverUri;
  final DateTime sharedAt;

  const SharedSnapshot({
    required this.shareId,
    required this.shareUri,
    required this.mediaType,
    required this.payload,
    required this.coverUri,
    required this.sharedAt,
  });

  String get title => payload['title'] as String;

  String get mediaLabel => switch (mediaType) {
        'movie' => '影视',
        'book' => '书籍',
        'game' => '游戏',
        'note' => '笔记',
        _ => '内容',
      };

  String get previewText {
    final values = switch (mediaType) {
      'movie' => _stringList('genres'),
      'book' => _stringList('authors'),
      'game' => _stringList('platforms'),
      'note' => _stringList('tags'),
      _ => const <String>[],
    };
    if (values.isNotEmpty) return values.join(' · ');
    final text =
        (payload[mediaType == 'note' ? 'content' : 'summary'] as String?)
            ?.trim();
    if (text == null || text.isEmpty) return '暂无补充信息';
    return text.length > 80 ? '${text.substring(0, 80)}…' : text;
  }

  Object buildEntry({
    required String id,
    required DateTime now,
    String? imagePath,
  }) {
    switch (mediaType) {
      case 'movie':
        return Movie(
          id: id,
          title: title,
          posterPath: imagePath,
          releaseDate: _date('release_date'),
          directors: _stringList('directors'),
          writers: _stringList('writers'),
          actors: _stringList('actors'),
          genres: _stringList('genres'),
          alternateTitles: _stringList('alternate_titles'),
          summary: _optionalString('summary'),
          rating: _rating,
          status: payload['status'] as String,
          category: payload['category'] as String,
          createdAt: now,
          updatedAt: now,
        );
      case 'book':
        return Book(
          id: id,
          title: title,
          coverPath: imagePath,
          authors: _stringList('authors'),
          translators: _stringList('translators'),
          alternateTitles: _stringList('alternate_titles'),
          publisher: _optionalString('publisher'),
          genres: _stringList('genres'),
          summary: _optionalString('summary'),
          rating: _rating,
          status: payload['status'] as String,
          category: payload['category'] as String,
          isbn: _optionalString('isbn'),
          publishDate: _date('publish_date'),
          createdAt: now,
          updatedAt: now,
        );
      case 'game':
        return Game(
          id: id,
          title: title,
          coverPath: imagePath,
          rating: _rating,
          status: payload['status'] as String,
          category: payload['category'] as String,
          platforms: _stringList('platforms'),
          versions: _stringList('versions'),
          genres: _stringList('genres'),
          developer: _stringList('developers'),
          releaseDate: _date('release_date'),
          summary: _optionalString('summary'),
          createdAt: now,
          updatedAt: now,
        );
      case 'note':
        return Note(
          id: id,
          title: title,
          content: payload['content'] as String,
          tags: _stringList('tags'),
          images: imagePath == null ? const [] : [imagePath],
          createdAt: _dateTime('created_at') ?? now,
          updatedAt: now,
        );
      default:
        throw const ShareImportException('不支持的分享类型');
    }
  }

  List<String> _stringList(String key) =>
      List<String>.from(payload[key] as List? ?? const []);

  String? _optionalString(String key) {
    final value = payload[key];
    return value is String && value.trim().isNotEmpty ? value : null;
  }

  DateTime? _date(String key) {
    final value = payload[key];
    return value is String ? DateTime.tryParse(value) : null;
  }

  DateTime? _dateTime(String key) {
    final value = payload[key];
    return value is String ? DateTime.tryParse(value)?.toLocal() : null;
  }

  double? get _rating {
    final value = payload['rating'];
    return value is num ? value.toDouble() : null;
  }
}

class ShareImportService {
  static const _maxResponseBytes = 128 * 1024;
  static const _maxCoverBytes = 5 * 1024 * 1024;
  static final _shareIdPattern = RegExp(r'^[A-Za-z0-9_-]{22,}$');

  final http.Client _client;
  final bool _ownsClient;
  final Set<String> _allowedOrigins;

  ShareImportService({http.Client? client, Set<String>? allowedOrigins})
      : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _allowedOrigins = allowedOrigins ??
            {
              _originOf(ServerConfig.shareWebBase),
              _originOf(ServerConfig.productionShareWebBase),
            };

  void dispose() {
    if (_ownsClient) _client.close();
  }

  Future<SharedSnapshot> fetchFromScannedValue(String rawValue) async {
    final shareUri = parseShareUri(rawValue);
    final shareId = shareUri.pathSegments[1];
    final apiUri = _withoutQuery(
      shareUri,
      path: '/api/shares/$shareId',
    );

    try {
      final response = await _client.get(apiUri, headers: const {
        'Accept': 'application/json'
      }).timeout(const Duration(seconds: 15));
      if (response.statusCode == 404) {
        throw const ShareImportException('分享不存在或已不可用');
      }
      if (response.statusCode != 200) {
        throw const ShareImportException('读取分享失败，请稍后重试');
      }
      if (response.bodyBytes.length > _maxResponseBytes) {
        throw const ShareImportException('分享数据过大');
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map || decoded['code'] != 0 || decoded['data'] is! Map) {
        throw const FormatException();
      }
      final data = Map<String, dynamic>.from(decoded['data'] as Map);
      final payloadValue = data['payload'];
      if (payloadValue is! Map) throw const FormatException();
      final payload = Map<String, dynamic>.from(payloadValue);
      final mediaType = data['media_type'];
      final sharedAt = DateTime.tryParse(data['created_at']?.toString() ?? '');
      if (data['share_id'] != shareId ||
          mediaType is! String ||
          !const {'movie', 'book', 'game', 'note'}.contains(mediaType) ||
          payload['media_type'] != mediaType ||
          payload['title'] is! String ||
          (payload['title'] as String).trim().isEmpty ||
          sharedAt == null) {
        throw const FormatException();
      }

      Uri? coverUri;
      final coverValue = data['cover_url'];
      if (coverValue != null) {
        coverUri = Uri.tryParse(coverValue.toString());
        if (coverUri == null ||
            _origin(coverUri) != _origin(shareUri) ||
            coverUri.path != '/share-assets/$shareId/cover.webp') {
          throw const FormatException();
        }
      }
      return SharedSnapshot(
        shareId: shareId,
        shareUri: shareUri,
        mediaType: mediaType,
        payload: payload,
        coverUri: coverUri,
        sharedAt: sharedAt.toLocal(),
      );
    } on ShareImportException {
      rethrow;
    } on TimeoutException {
      throw const ShareImportException('读取分享超时，请检查网络');
    } on FormatException {
      throw const ShareImportException('分享数据格式无效');
    } catch (_) {
      throw const ShareImportException('无法连接分享服务，请检查网络');
    }
  }

  Uri parseShareUri(String rawValue) {
    final uri = Uri.tryParse(rawValue.trim());
    if (uri == null ||
        !_allowedOrigins.contains(_origin(uri)) ||
        uri.userInfo.isNotEmpty ||
        uri.pathSegments.length != 2 ||
        uri.pathSegments.first != 's' ||
        !_shareIdPattern.hasMatch(uri.pathSegments[1])) {
      throw const ShareImportException('这不是有效的 MookNote 分享二维码');
    }
    return _withoutQuery(uri);
  }

  Future<String?> downloadCover(
    SharedSnapshot snapshot,
    String entryId, {
    required bool cloudMode,
  }) async {
    final uri = snapshot.coverUri;
    if (uri == null) return null;
    try {
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200 ||
          response.bodyBytes.isEmpty ||
          response.bodyBytes.length > _maxCoverBytes ||
          !(response.headers['content-type'] ?? '').startsWith('image/')) {
        return null;
      }
      return _persistCover(
        snapshot.mediaType,
        entryId,
        response.bodyBytes,
        cloudMode: cloudMode,
      );
    } catch (_) {
      return null;
    }
  }

  Future<String> _persistCover(
    String mediaType,
    String entryId,
    Uint8List bytes, {
    required bool cloudMode,
  }) async {
    const fileName = 'shared_cover.webp';
    final folder = switch (mediaType) {
      'movie' => 'movies',
      'book' => 'books',
      'game' => 'games',
      'note' => 'notes',
      _ => throw const ShareImportException('不支持的分享类型'),
    };
    if (cloudMode) {
      final temp = File(p.join(
        Directory.systemTemp.path,
        'mooknote_${entryId}_$fileName',
      ));
      await temp.writeAsBytes(bytes, flush: true);
      try {
        return await CloudImageUpload.persist(
          logicalPath: '$folder/$entryId/$fileName',
          localAbsPath: temp.path,
          cloudMode: true,
        );
      } finally {
        try {
          await temp.delete();
        } catch (_) {}
      }
    }

    final helper = ImagePathHelper.instance;
    final targetPath = switch (mediaType) {
      'movie' => await helper.getMoviePosterPath(entryId, fileName),
      'book' => await helper.getBookCoverPath(entryId, fileName),
      'game' => await helper.getGameCoverPath(entryId, fileName),
      'note' => await helper.getNoteImagePath(entryId, fileName),
      _ => throw const ShareImportException('不支持的分享类型'),
    };
    await helper.ensureDirExists(p.dirname(targetPath));
    await File(targetPath).writeAsBytes(bytes, flush: true);
    return targetPath;
  }

  static Uri _withoutQuery(Uri uri, {String? path}) => Uri(
        scheme: uri.scheme,
        host: uri.host,
        port: uri.hasPort ? uri.port : null,
        path: path ?? uri.path,
      );

  static String _originOf(String raw) => _origin(Uri.parse(raw));

  static String _origin(Uri uri) {
    if (!uri.hasScheme || uri.host.isEmpty) return '';
    final port = uri.hasPort ? ':${uri.port}' : '';
    return '${uri.scheme.toLowerCase()}://${uri.host.toLowerCase()}$port';
  }
}
