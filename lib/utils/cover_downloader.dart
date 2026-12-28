import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'image_path_helper.dart';

/// 下载封面并落到对应媒体目录，返回本地路径；全部候选失败返回 null。
/// [urls] 按顺序尝试（用于竖图 → 横图等回退链）。
/// [client] 由调用方提供时（如需走代理）不在此关闭。
Future<String?> downloadCoverTo({
  required String mediaType,
  required String entityId,
  required List<String> urls,
  required Map<String, String> headers,
  http.Client? client,
  Duration timeout = const Duration(seconds: 20),
  String Function(String url)? normalizeUrl,
}) async {
  for (final candidate in urls) {
    final url = normalizeUrl == null ? candidate : normalizeUrl(candidate);
    if (url.isEmpty || !url.startsWith('http')) continue;
    final path = await _downloadOne(
      mediaType: mediaType,
      entityId: entityId,
      url: url,
      headers: headers,
      client: client,
      timeout: timeout,
    );
    if (path != null) return path;
  }
  return null;
}

Future<String?> _downloadOne({
  required String mediaType,
  required String entityId,
  required String url,
  required Map<String, String> headers,
  http.Client? client,
  required Duration timeout,
}) async {
  try {
    final uri = Uri.parse(url);
    final resp = await (client == null
            ? http.get(uri, headers: headers)
            : client.get(uri, headers: headers))
        .timeout(timeout);
    if (resp.statusCode != 200) return null;
    final contentType = resp.headers['content-type'];
    if (contentType != null && !contentType.startsWith('image/')) return null;

    final fileName = 'cover_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final helper = ImagePathHelper.instance;
    final targetPath = switch (mediaType) {
      'movie' => await helper.getMoviePosterPath(entityId, fileName),
      'book' => await helper.getBookCoverPath(entityId, fileName),
      _ => await helper.getGameCoverPath(entityId, fileName),
    };
    await helper.ensureDirExists(p.dirname(targetPath));
    await File(targetPath).writeAsBytes(resp.bodyBytes);
    return targetPath;
  } catch (_) {
    return null;
  }
}
