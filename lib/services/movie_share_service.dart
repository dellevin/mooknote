import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../l10n/app_strings.dart';
import '../models/data_models.dart';
import '../utils/markdown_utils.dart';
import '../utils/server_config.dart';

class MovieSharePayload {
  static const int titleMaxLength = 200;
  static const int summaryMaxLength = 5000;
  static const int listMaxItems = 20;

  final String title;
  final List<String> alternateTitles;
  final DateTime? releaseDate;
  final List<String> directors;
  final List<String> writers;
  final List<String> actors;
  final List<String> genres;
  final String? summary;
  final double? rating;
  final String category;
  final String status;

  const MovieSharePayload({
    required this.title,
    required this.alternateTitles,
    required this.releaseDate,
    required this.directors,
    required this.writers,
    required this.actors,
    required this.genres,
    required this.summary,
    required this.rating,
    required this.category,
    required this.status,
  });

  factory MovieSharePayload.fromMovie(Movie movie) {
    final plainSummary = markdownToPlainText(movie.summary ?? '');
    return MovieSharePayload(
      title: movie.title,
      alternateTitles: movie.alternateTitles,
      releaseDate: movie.releaseDate,
      directors: movie.directors,
      writers: movie.writers,
      actors: movie.actors,
      genres: movie.genres,
      summary: plainSummary.isEmpty ? null : plainSummary,
      rating: movie.rating,
      category: movie.category,
      status: movie.status,
    );
  }

  Map<String, dynamic> toJson() => {
        'media_type': 'movie',
        'title': _requiredText(title, titleMaxLength),
        'alternate_titles': _cleanList(alternateTitles, 100),
        'release_date': _formatReleaseDate(releaseDate),
        'directors': _cleanList(directors, 100),
        'writers': _cleanList(writers, 100),
        'actors': _cleanList(actors, 100),
        'genres': _cleanList(genres, 50),
        'summary': _optionalText(summary, summaryMaxLength),
        'rating': _cleanRating(rating),
        'category': _allowedCategory.contains(category) ? category : 'movie',
        'status': _allowedStatus.contains(status) ? status : 'want_to_watch',
      };

  static const _allowedCategory = {
    'movie',
    'tv',
    'anime',
    'variety',
    'documentary',
    'short',
    'other',
  };
  static const _allowedStatus = {
    'watched',
    'watching',
    'want_to_watch',
    'abandoned',
  };

  static String _cleanControlCharacters(String value) => value.replaceAll(
        RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]'),
        ' ',
      );

  static String _truncate(String value, int maxRunes) {
    final cleaned = _cleanControlCharacters(value).trim();
    if (cleaned.isEmpty) return '';
    final runes = cleaned.runes.toList(growable: false);
    if (runes.length <= maxRunes) return cleaned;
    return '${String.fromCharCodes(runes.take(maxRunes - 1))}…';
  }

  static String _requiredText(
    String value,
    int maxRunes, {
    String fallback = '未命名影视',
  }) {
    final truncated = _truncate(value, maxRunes);
    return truncated.isEmpty ? fallback : truncated;
  }

  static String? _optionalText(String? value, int maxRunes) {
    if (value == null) return null;
    final truncated = _truncate(value, maxRunes);
    return truncated.isEmpty ? null : truncated;
  }

  static List<String> _cleanList(List<String> values, int itemMaxLength) {
    final result = <String>[];
    for (final value in values) {
      final cleaned = _truncate(value, itemMaxLength);
      if (cleaned.isNotEmpty) result.add(cleaned);
      if (result.length == listMaxItems) break;
    }
    return result;
  }

  static double? _cleanRating(double? value) {
    if (value == null || !value.isFinite) return null;
    return value.clamp(0, 10).toDouble();
  }

  static String? _formatReleaseDate(DateTime? value) {
    if (value == null || value.year < 1 || value.year > 9999) return null;
    // release_date 是日历日期，不做 toLocal/toUtc 转换。
    final year = value.year.toString().padLeft(4, '0');
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}

class BookSharePayload {
  final Book book;

  const BookSharePayload(this.book);

  Map<String, dynamic> toJson() {
    final summary = markdownToPlainText(book.summary ?? '');
    return {
      'media_type': 'book',
      'title':
          MovieSharePayload._requiredText(book.title, 200, fallback: '未命名书籍'),
      'alternate_titles':
          MovieSharePayload._cleanList(book.alternateTitles, 100),
      'authors': MovieSharePayload._cleanList(book.authors, 100),
      'translators': MovieSharePayload._cleanList(book.translators, 100),
      'publisher': MovieSharePayload._optionalText(book.publisher, 200),
      'genres': MovieSharePayload._cleanList(book.genres, 50),
      'summary': MovieSharePayload._optionalText(summary, 5000),
      'rating': MovieSharePayload._cleanRating(book.rating),
      'category': _categories.contains(book.category) ? book.category : 'book',
      'status': _statuses.contains(book.status) ? book.status : 'want_to_read',
      'isbn': MovieSharePayload._optionalText(book.isbn, 50),
      'publish_date': MovieSharePayload._formatReleaseDate(book.publishDate),
    };
  }

  static const _categories = {'book', 'novel', 'comic', 'newspaper', 'paper'};
  static const _statuses = {'read', 'reading', 'want_to_read', 'abandoned'};
}

class GameSharePayload {
  final Game game;

  const GameSharePayload(this.game);

  Map<String, dynamic> toJson() {
    final summary = markdownToPlainText(game.summary ?? '');
    return {
      'media_type': 'game',
      'title':
          MovieSharePayload._requiredText(game.title, 200, fallback: '未命名游戏'),
      'platforms': MovieSharePayload._cleanList(game.platforms, 100),
      'versions': MovieSharePayload._cleanList(game.versions, 100),
      'genres': MovieSharePayload._cleanList(game.genres, 50),
      'developers': MovieSharePayload._cleanList(game.developer, 100),
      'release_date': MovieSharePayload._formatReleaseDate(game.releaseDate),
      'summary': MovieSharePayload._optionalText(summary, 5000),
      'rating': MovieSharePayload._cleanRating(game.rating),
      'category':
          _categories.contains(game.category) ? game.category : 'digital',
      'status': _statuses.contains(game.status) ? game.status : 'want_to_play',
    };
  }

  static const _categories = {'digital', 'cartridge', 'disc'};
  static const _statuses = {
    'completed',
    'playing',
    'want_to_play',
    'abandoned'
  };
}

class NoteSharePayload {
  final Note note;

  const NoteSharePayload(this.note);

  Map<String, dynamic> toJson() {
    return {
      'media_type': 'note',
      'title':
          MovieSharePayload._requiredText(note.title, 200, fallback: '无标题'),
      'content':
          MovieSharePayload._truncate(markdownToPlainText(note.content), 20000),
      'tags': MovieSharePayload._cleanList(note.tags, 50),
      'created_at': note.createdAt.toUtc().toIso8601String(),
    };
  }
}

class MovieShareResult {
  final String shareId;
  final String url;
  final DateTime createdAt;

  const MovieShareResult({
    required this.shareId,
    required this.url,
    required this.createdAt,
  });

  factory MovieShareResult.fromJson(Map<String, dynamic> json) {
    final shareId = json['share_id'];
    final url = json['url'];
    final createdAt = json['created_at'];
    if (shareId is! String ||
        shareId.isEmpty ||
        url is! String ||
        Uri.tryParse(url)?.hasScheme != true ||
        createdAt is! String) {
      throw const FormatException();
    }
    final parsedCreatedAt = DateTime.tryParse(createdAt);
    if (parsedCreatedAt == null) throw const FormatException();
    return MovieShareResult(
      shareId: shareId,
      url: url,
      createdAt: parsedCreatedAt,
    );
  }
}

class MovieShareException implements Exception {
  final String message;

  const MovieShareException(this.message);

  @override
  String toString() => message;
}

typedef MovieCoverLoader = Future<Uint8List?> Function(Movie movie);

class MovieShareService {
  static const int _maxOriginalCoverBytes = 20 * 1024 * 1024;
  static const int _maxCoverBytes = 5 * 1024 * 1024;
  static const int _maxSourcePixels = 25000000;
  static const int _maxApiSuccessResponseBytes = 1024 * 1024;
  static const int _maxApiErrorResponseBytes = 64 * 1024;
  static const Duration _shareTimeout = Duration(seconds: 30);
  static const Duration _coverTimeout = Duration(seconds: 20);

  // 现有服务端使用明文 HTTP 的云主机；其他 HTTP 地址仅在 debug 下
  // 允许匹配当前配置的 API 主机。HTTPS 海报源不受此限制。
  static const _cloudHttpHosts = {
    'api.mooknote.iletter.top',
    'vipapi.mooknote.iletter.top',
  };

  final http.Client _client;
  final bool _ownsClient;
  final String _apiUrl;
  final MovieCoverLoader? _customCoverLoader;

  MovieShareService({
    http.Client? client,
    String? apiUrl,
    MovieCoverLoader? coverLoader,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _apiUrl = apiUrl ?? '${ServerConfig.movieShareApiBase}/shares',
        _customCoverLoader = coverLoader;

  void dispose() {
    if (_ownsClient) _client.close();
  }

  Future<MovieShareResult> createShare(Movie movie) {
    return _createShare(
      MovieSharePayload.fromMovie(movie).toJson(),
      () => _customCoverLoader != null
          ? _customCoverLoader(movie)
          : _loadCoverPath(movie.posterPath),
    );
  }

  Future<MovieShareResult> createBookShare(Book book) {
    return _createShare(
      BookSharePayload(book).toJson(),
      () => _loadCoverPath(book.coverPath),
    );
  }

  Future<MovieShareResult> createGameShare(Game game) {
    return _createShare(
      GameSharePayload(game).toJson(),
      () => _loadCoverPath(game.coverPath),
    );
  }

  Future<MovieShareResult> createNoteShare(Note note) {
    return _createShare(
      NoteSharePayload(note).toJson(),
      () => _loadCoverPath(note.images.isEmpty ? null : note.images.first),
    );
  }

  Future<MovieShareResult> _createShare(
    Map<String, dynamic> sharePayload,
    Future<Uint8List?> Function() coverLoader,
  ) async {
    final payload = jsonEncode(sharePayload);
    if (utf8.encode(payload).length > 64 * 1024) {
      throw MovieShareException('分享内容过长，请精简简介后重试'.tr);
    }

    final request = http.MultipartRequest('POST', Uri.parse(_apiUrl));
    request.fields['payload'] = payload;

    final Uint8List? coverBytes;
    try {
      coverBytes = await coverLoader();
    } on MovieShareException {
      rethrow;
    } catch (_) {
      throw MovieShareException('封面读取失败，请更换封面后重试'.tr);
    }

    if (coverBytes != null) {
      request.files.add(http.MultipartFile.fromBytes(
        'cover',
        coverBytes,
        filename: 'cover.png',
      ));
    }

    try {
      final response = await _sendAndRead(
        request,
        timeout: _shareTimeout,
        maxBytes: _maxApiSuccessResponseBytes,
        errorMaxBytes: _maxApiErrorResponseBytes,
      );
      if (response.statusCode != 201) {
        throw MovieShareException(_messageForStatus(response.statusCode));
      }
      final decoded = jsonDecode(utf8.decode(response.bytes));
      if (decoded is! Map || decoded['code'] != 0 || decoded['data'] is! Map) {
        throw const FormatException();
      }
      final result = MovieShareResult.fromJson(
        Map<String, dynamic>.from(decoded['data'] as Map),
      );
      return MovieShareResult(
        shareId: result.shareId,
        url: ServerConfig.sharePageUrl(result.shareId),
        createdAt: result.createdAt,
      );
    } on MovieShareException {
      rethrow;
    } on FormatException {
      throw MovieShareException('分享服务返回了无效数据，请稍后重试'.tr);
    } on TypeError {
      throw MovieShareException('分享服务返回了无效数据，请稍后重试'.tr);
    } catch (_) {
      throw MovieShareException('无法连接分享服务，请检查网络后重试'.tr);
    }
  }

  Future<Uint8List?> _loadCoverPath(String? rawPath) async {
    final path = rawPath?.trim();
    if (path == null || path.isEmpty) return null;

    final uri = Uri.tryParse(path);
    if (uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'http' || uri.scheme == 'https')) {
      return _downloadCover(uri);
    }
    return _loadLocalCover(path);
  }

  Future<Uint8List?> _loadLocalCover(String path) async {
    final file = File(path);
    if (!await file.exists()) return null;
    final length = await file.length();
    if (length > _maxOriginalCoverBytes) {
      throw MovieShareException('封面原图过大，请更换较小的封面'.tr);
    }
    final original = await file.readAsBytes();
    return _normalizeCover(original);
  }

  Future<Uint8List?> _downloadCover(Uri initialUri) async {
    var uri = initialUri;
    final stopwatch = Stopwatch()..start();

    for (var redirects = 0; redirects <= 3; redirects++) {
      _ensureAllowedCoverUri(uri);
      final remaining = _coverTimeout - stopwatch.elapsed;
      if (remaining <= Duration.zero) throw TimeoutException('cover timeout');

      final request = http.Request('GET', uri)..followRedirects = false;
      final response = await _sendAndRead(
        request,
        timeout: remaining,
        maxBytes: _maxCoverBytes,
      );

      if (response.statusCode >= 300 &&
          response.statusCode < 400 &&
          response.location != null) {
        if (redirects == 3) {
          throw MovieShareException('封面下载失败：重定向次数过多'.tr);
        }
        final location = Uri.tryParse(response.location!);
        if (location == null) {
          throw MovieShareException('封面下载失败：地址无效'.tr);
        }
        uri = uri.resolveUri(location);
        continue;
      }
      if (response.statusCode != 200) {
        throw MovieShareException(
            '封面下载失败（HTTP {code}）'.trf({'code': response.statusCode}));
      }
      if (response.truncated) {
        throw MovieShareException('封面图片超过 5 MiB，请更换较小的封面'.tr);
      }
      return _normalizeCover(response.bytes);
    }
    return null;
  }

  void _ensureAllowedCoverUri(Uri uri) {
    if (uri.host.isEmpty) {
      throw MovieShareException('封面地址无效'.tr);
    }
    if (uri.scheme == 'https') return;
    if (uri.scheme != 'http' || !_isAllowedHttpHost(uri.host)) {
      throw MovieShareException('当前封面 HTTP 地址不在允许列表中'.tr);
    }
  }

  bool _isAllowedHttpHost(String host) {
    final normalized = host.toLowerCase();
    if (_cloudHttpHosts.contains(normalized)) return true;
    if (!kDebugMode) return false;

    final configuredUris = [
      ServerConfig.baseUrl,
      ServerConfig.apiBase,
      ServerConfig.movieShareApiBase,
      _apiUrl,
    ];
    return configuredUris.any((raw) {
      final uri = Uri.tryParse(raw);
      return uri != null &&
          uri.scheme == 'http' &&
          uri.host.toLowerCase() == normalized;
    });
  }

  Future<Uint8List?> _normalizeCover(Uint8List original) async {
    if (original.isEmpty) return null;

    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(original);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final width = descriptor.width;
      final height = descriptor.height;
      if (width <= 0 || height <= 0) {
        throw const FormatException('invalid image dimensions');
      }
      if (width > _maxSourcePixels ~/ height ||
          width * height > _maxSourcePixels) {
        throw MovieShareException('封面像素过大，请更换较小的封面'.tr);
      }

      for (final maxSize in const [1200, 900, 600]) {
        final png =
            await _encodeCoverAtSize(descriptor, width, height, maxSize);
        if (png == null) return null;
        if (png.length <= _maxCoverBytes) return png;
      }
      throw MovieShareException('封面压缩后仍超过 5 MiB，请更换较小的封面'.tr);
    } on MovieShareException {
      rethrow;
    } catch (_) {
      throw MovieShareException('封面图片无法解码，请更换 JPG、PNG 或 WebP 封面'.tr);
    } finally {
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  Future<Uint8List?> _encodeCoverAtSize(
    ui.ImageDescriptor descriptor,
    int sourceWidth,
    int sourceHeight,
    int maxSize,
  ) async {
    ui.Codec? codec;
    ui.Image? image;
    try {
      int? targetWidth;
      int? targetHeight;
      if (sourceWidth > maxSize || sourceHeight > maxSize) {
        if (sourceWidth >= sourceHeight) {
          targetWidth = maxSize;
        } else {
          targetHeight = maxSize;
        }
      }
      codec = await descriptor.instantiateCodec(
        targetWidth: targetWidth,
        targetHeight: targetHeight,
      );
      final frame = await codec.getNextFrame();
      image = frame.image;
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return null;
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }

  Future<_BoundedResponse> _sendAndRead(
    http.BaseRequest request, {
    required Duration timeout,
    required int maxBytes,
    int? errorMaxBytes,
  }) async {
    final stopwatch = Stopwatch()..start();
    final response = await _client.send(request).timeout(timeout);
    final remaining = timeout - stopwatch.elapsed;
    if (remaining <= Duration.zero) {
      throw TimeoutException('response timeout');
    }

    final limit = response.statusCode == 201 && errorMaxBytes != null
        ? maxBytes
        : (errorMaxBytes ?? maxBytes);
    final result = await _readAtMost(response.stream, limit, remaining);
    return _BoundedResponse(response.statusCode, result.bytes, result.truncated,
        response.headers['location']);
  }

  Future<_BoundedBytes> _readAtMost(
    http.ByteStream stream,
    int maxBytes,
    Duration timeout,
  ) {
    final completer = Completer<_BoundedBytes>();
    final builder = BytesBuilder(copy: false);
    StreamSubscription<List<int>>? subscription;
    late Timer timer;
    var settled = false;

    void finish(_BoundedBytes value) {
      if (settled) return;
      settled = true;
      timer.cancel();
      completer.complete(value);
    }

    timer = Timer(timeout, () {
      subscription?.cancel();
      if (!settled) {
        settled = true;
        completer.completeError(TimeoutException('response stream timeout'));
      }
      timer.cancel();
    });

    subscription = stream.listen(
      (chunk) {
        if (settled) return;
        if (builder.length + chunk.length > maxBytes) {
          finish(_BoundedBytes(builder.takeBytes(), truncated: true));
          subscription?.cancel();
          return;
        }
        builder.add(chunk);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!settled) {
          settled = true;
          timer.cancel();
          completer.completeError(error, stackTrace);
        }
      },
      onDone: () =>
          finish(_BoundedBytes(builder.takeBytes(), truncated: false)),
      cancelOnError: true,
    );
    if (settled) subscription.cancel();
    return completer.future;
  }

  static String _messageForStatus(int statusCode) {
    switch (statusCode) {
      case 400:
        return '分享内容不符合要求，请检查内容信息'.tr;
      case 413:
        return '封面或分享内容过大，请更换较小的封面'.tr;
      case 415:
        return '封面格式不受支持，请使用 JPG、PNG 或 WebP 图片'.tr;
      case 429:
        return '操作过于频繁，请稍后重试'.tr;
      case 503:
        return '分享服务繁忙，请稍后重试'.tr;
      case 507:
        return '分享存储空间已满，请稍后重试'.tr;
      default:
        return '生成分享链接失败，请稍后重试'.tr;
    }
  }
}

class _BoundedResponse {
  final int statusCode;
  final Uint8List bytes;
  final bool truncated;
  final String? location;

  const _BoundedResponse(
    this.statusCode,
    this.bytes,
    this.truncated,
    this.location,
  );
}

class _BoundedBytes {
  final Uint8List bytes;
  final bool truncated;

  const _BoundedBytes(this.bytes, {required this.truncated});
}
