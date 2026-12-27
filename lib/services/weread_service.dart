import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../utils/image_path_helper.dart';

/// 网络不通 / 请求失败
class WereadNetworkException implements Exception {}

/// 微信读书搜索结果条目（解析自 /web/search/global）
class WereadSearchItem {
  const WereadSearchItem({
    required this.bookId,
    required this.deepLink,
    required this.title,
    this.author = '',
    this.coverUrl = '',
    this.publisher = '',
    this.intro = '',
    this.recommendValue,
    this.soldout = false,
  });

  final String bookId;

  /// 详情深链（`/book-detail?…&v=<hash>`），入库时用它抓详情页 HTML
  final String deepLink;

  final String title;
  final String author;
  final String coverUrl;
  final String publisher;
  final String intro;

  /// 推荐值原始值（930 = 93.0%），只展示，不写入 rating
  final int? recommendValue;

  final bool soldout;

  /// 推荐值百分比（93.0），无推荐值时 null
  double? get recommendPercent =>
      recommendValue == null ? null : recommendValue! / 10;

  String get recommendText {
    final percent = recommendPercent;
    if (percent == null) return '';
    return '${percent.toStringAsFixed(1)}%';
  }
}

/// 微信读书网页匿名搜索服务：免登录、免 key，最多 3 页
class WereadService {
  WereadService._();
  static final WereadService instance = WereadService._();

  static const String _base = 'https://weread.qq.com';

  /// 每页条数（maxIdx 按此对齐）
  static const int pageSize = 20;

  /// 可靠结果只有前约 3 页，之后进入模糊兜底，不再翻
  static const int maxPages = 3;

  static const Map<String, String> _headers = {
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
        'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
    'Accept-Language': 'zh-CN,zh;q=0.9',
  };

  /// 搜索第 [page] 页（从 0 开始）
  Future<List<WereadSearchItem>> searchPage(String keyword, int page) async {
    final maxIdx = page * pageSize;
    final uri = Uri.parse('$_base/web/search/global'
        '?keyword=${Uri.encodeQueryComponent(keyword)}&maxIdx=$maxIdx&count=$pageSize');
    http.Response resp;
    try {
      resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      throw WereadNetworkException();
    }
    if (resp.statusCode != 200) throw WereadNetworkException();
    try {
      final json = jsonDecode(utf8.decode(resp.bodyBytes));
      if (json is! Map) throw WereadNetworkException();
      return _parseBooks((json['books'] as List?) ?? const []);
    } on WereadNetworkException {
      rethrow;
    } catch (_) {
      throw WereadNetworkException();
    }
  }

  /// 下载封面到本地书籍封面目录，失败返回 null
  Future<String?> downloadCover(String url, String bookId) async {
    if (url.isEmpty || !url.startsWith('http')) return null;
    try {
      final resp = await http
          .get(Uri.parse(url), headers: _headers)
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode != 200) return null;
      final contentType = resp.headers['content-type'];
      if (contentType != null && !contentType.startsWith('image/')) return null;

      final fileName = 'cover_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final targetPath =
          await ImagePathHelper.instance.getBookCoverPath(bookId, fileName);
      await ImagePathHelper.instance.ensureDirExists(p.dirname(targetPath));
      await File(targetPath).writeAsBytes(resp.bodyBytes);
      return targetPath;
    } catch (e) {
      debugPrint('微信读书封面下载失败: $e');
      return null;
    }
  }

  static List<WereadSearchItem> _parseBooks(List raw) {
    final items = <WereadSearchItem>[];
    for (final entry in raw.whereType<Map>()) {
      final info = entry['bookInfo'];
      if (info is! Map) continue;
      final bookId = (info['bookId'] ?? '').toString();
      final title = (info['title'] ?? '').toString().trim();
      if (bookId.isEmpty || title.isEmpty) continue;
      final rating = (info['newRating'] as num?)?.toInt();
      items.add(WereadSearchItem(
        bookId: bookId,
        deepLink: (info['deepLink'] ?? '').toString(),
        title: title,
        author: (info['author'] ?? '').toString().trim(),
        coverUrl: (info['cover'] ?? '').toString(),
        publisher: (info['publisher'] ?? '').toString().trim(),
        intro: (info['intro'] ?? '').toString().trim(),
        recommendValue: rating == null || rating <= 0 ? null : rating,
        soldout: (info['soldout'] as num?)?.toInt() == 1,
      ));
    }
    return items;
  }
}
