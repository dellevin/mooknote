import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/server_config.dart';

class GenreIconAsset {
  const GenreIconAsset({required this.url, required this.sha256});

  final Uri url;
  final String sha256;
}

/// 服务端类型 SVG 图标清单与本地内容寻址缓存。
class GenreIconService {
  GenreIconService({
    http.Client? client,
    String apiUrl = ServerConfig.genreIconsUrl,
    Future<Directory> Function()? cacheDirectory,
    Duration timeout = const Duration(seconds: 5),
  })  : _client = client ?? http.Client(),
        _apiUri = Uri.parse(apiUrl),
        _cacheDirectory = cacheDirectory ?? getApplicationDocumentsDirectory,
        _timeout = timeout;

  static final GenreIconService instance = GenreIconService();

  static const _manifestKey = 'genre_icon_manifest_v1';
  static const _etagKey = 'genre_icon_manifest_etag_v1';
  static const _maxManifestBytes = 256 * 1024;
  static const _maxSvgBytes = 64 * 1024;
  static const _maxIcons = 500;

  final http.Client _client;
  final Uri _apiUri;
  final Future<Directory> Function() _cacheDirectory;
  final Duration _timeout;

  final Map<String, Map<String, GenreIconAsset>> _icons = {};
  final Map<String, Future<String?>> _svgLoads = {};
  Future<void>? _loadingManifest;

  Future<String?> svgFor(String mediaType, String genre) async {
    await _ensureManifest();
    final asset = _icons[mediaType]?[genre];
    if (asset == null) return null;
    final key = '$mediaType\u0000$genre\u0000${asset.sha256}';
    return _svgLoads.putIfAbsent(key, () => _loadSvg(asset));
  }

  Future<void> refresh() async {
    final activeLoad = _loadingManifest;
    if (activeLoad != null) await activeLoad;
    _svgLoads.clear();
    await _ensureManifest();
  }

  Future<void> _ensureManifest() {
    final activeLoad = _loadingManifest;
    if (activeLoad != null) return activeLoad;

    final load = _loadManifest();
    _loadingManifest = load;
    return load.whenComplete(() {
      if (identical(_loadingManifest, load)) _loadingManifest = null;
    });
  }

  Future<void> _loadManifest() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_manifestKey);
    if (cached != null) {
      _applyManifest(cached);
    }

    try {
      final headers = <String, String>{};
      final etag = prefs.getString(_etagKey);
      if (etag != null && etag.isNotEmpty) headers['If-None-Match'] = etag;
      final response =
          await _client.get(_apiUri, headers: headers).timeout(_timeout);
      if (response.statusCode == 304) return;
      if (response.statusCode != 200 ||
          response.bodyBytes.length > _maxManifestBytes) {
        return;
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map || decoded['code'] != 0 || decoded['data'] is! Map) {
        return;
      }
      final manifest = jsonEncode(decoded['data']);
      if (!_applyManifest(manifest)) return;
      await prefs.setString(_manifestKey, manifest);
      final responseEtag = response.headers['etag'];
      if (responseEtag != null && responseEtag.isNotEmpty) {
        await prefs.setString(_etagKey, responseEtag);
      }
    } catch (_) {
      // 离线或服务端不可用时保留已加载的本地清单。
    }
  }

  bool _applyManifest(String raw) {
    try {
      final data = jsonDecode(raw);
      if (data is! Map || data['schema_version'] != 1) return false;
      final rawIcons = data['icons'];
      if (rawIcons is! Map) return false;
      final parsed = <String, Map<String, GenreIconAsset>>{};
      var count = 0;
      for (final mediaType in const ['movie', 'book', 'game']) {
        final mediaIcons = rawIcons[mediaType];
        if (mediaIcons is! Map) continue;
        final values = <String, GenreIconAsset>{};
        for (final entry in mediaIcons.entries) {
          if (++count > _maxIcons) return false;
          final genre = entry.key;
          final icon = entry.value;
          if (genre is! String || genre.isEmpty || icon is! Map) continue;
          final url = icon['url'];
          final digest = icon['sha256'];
          if (url is! String ||
              digest is! String ||
              !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
            continue;
          }
          final resolved = _apiUri.resolve(url);
          if (resolved.scheme != _apiUri.scheme ||
              resolved.authority != _apiUri.authority) {
            continue;
          }
          values[genre] = GenreIconAsset(url: resolved, sha256: digest);
        }
        parsed[mediaType] = values;
      }
      _icons
        ..clear()
        ..addAll(parsed);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<String?> _loadSvg(GenreIconAsset asset) async {
    try {
      final root = await _cacheDirectory();
      final directory =
          Directory('${root.path}${Platform.pathSeparator}genre_icons');
      await directory.create(recursive: true);
      final file = File(
        '${directory.path}${Platform.pathSeparator}${asset.sha256}.svg',
      );
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        if (_validSvg(bytes, asset.sha256)) return utf8.decode(bytes);
        await file.delete();
      }

      final response = await _client.get(asset.url).timeout(_timeout);
      if (response.statusCode != 200 ||
          !_validSvg(response.bodyBytes, asset.sha256)) {
        return null;
      }
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsBytes(response.bodyBytes, flush: true);
      if (await file.exists()) await file.delete();
      await temporary.rename(file.path);
      return utf8.decode(response.bodyBytes);
    } catch (_) {
      return null;
    }
  }

  bool _validSvg(List<int> bytes, String expectedDigest) {
    if (bytes.isEmpty || bytes.length > _maxSvgBytes) return false;
    if (sha256.convert(bytes).toString() != expectedDigest) return false;
    try {
      final text = utf8.decode(bytes);
      return text.trimLeft().startsWith('<svg') || text.contains('<svg ');
    } catch (_) {
      return false;
    }
  }
}
