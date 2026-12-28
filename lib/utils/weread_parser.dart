import 'dart:convert';
import 'package:http/http.dart' as http;

import 'text_utils.dart';

/// 微信读书书籍页直接抓取：页面为服务端渲染，匿名 GET 即可（无需登录/密钥）。
/// 书名/作者/ISBN 优先取 ld+json；简介与版权块（出版社/出版时间/字数/分类）
/// 来自 introDialog_content_*；推荐值仅用于预览展示，不写入 rating。
/// 抓取/解析失败返回 null，调用方回退 WebView 内 JS 提取。
const _headers = {
  'User-Agent': webUserAgent,
  'Accept-Language': 'zh-CN,zh;q=0.9',
};

/// 分类拆分：按 - · / 分段，≥2 段时丢弃第一段货架词（如「精品小说」），单段原样保留
String _normalizeGenres(String raw) {
  final parts = raw
      .split(RegExp(r'[-·/]'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  if (parts.length >= 2) parts.removeAt(0);
  return parts.join(',');
}

int _parseCount(String s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

/// 从 `window.__INITIAL_STATE__` 提取目录标题（reader.chapterInfos）。
/// 过滤「版权信息」类非正文条目；纯数字标题置空（列表按「第N章」展示）。
List<String> _parseChapters(String html) {
  const marker = 'window.__INITIAL_STATE__=';
  final start = html.indexOf(marker);
  if (start < 0) return const [];
  final brace = html.indexOf('{', start + marker.length);
  if (brace < 0) return const [];
  final end = _matchBrace(html, brace);
  if (end < 0) return const [];
  try {
    final state = jsonDecode(html.substring(brace, end + 1));
    final reader = state is Map ? state['reader'] : null;
    final list = reader is Map ? reader['chapterInfos'] : null;
    if (list is! List) return const [];
    final titles = <String>[];
    for (final e in list) {
      final raw = e is Map ? (e['title']?.toString().trim() ?? '') : '';
      if (raw.isEmpty || raw == '版权信息') continue;
      titles.add(RegExp(r'^\d+$').hasMatch(raw) ? '' : raw);
    }
    return titles;
  } catch (_) {
    return const [];
  }
}

/// 从 open 位置的 `{` 起找配对的 `}`（跳过字符串与转义）
int _matchBrace(String s, int open) {
  var depth = 0;
  var inStr = false;
  var esc = false;
  for (var i = open; i < s.length; i++) {
    final c = s[i];
    if (inStr) {
      if (esc) {
        esc = false;
      } else if (c == '\\') {
        esc = true;
      } else if (c == '"') {
        inStr = false;
      }
    } else if (c == '"') {
      inStr = true;
    } else if (c == '{') {
      depth++;
    } else if (c == '}') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}

/// 微信读书书籍页抓取
class WereadBookParser {
  /// 是否微信读书链接（详情页 / 阅读器 / 分享页均以 weread.qq.com 开头）
  static bool isWereadUrl(String url) => url.contains('weread.qq.com');

  /// App 分享链接 `weread.qq.com/book-detail?…&v=<hash>` 是客户端渲染页，
  /// 匿名 GET 无元数据；把 `v` 规范成服务端渲染的 `/web/bookDetail/<hash>`。
  /// 其它形态（bookDetail / appreader / reader）原样返回。
  static String normalizeUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return url;
    final v = uri.queryParameters['v'] ?? '';
    if (uri.path.contains('/book-detail') && v.isNotEmpty) {
      return 'https://weread.qq.com/web/bookDetail/$v';
    }
    return url;
  }

  /// 抓取并解析书籍信息；只有书名缺失才视为失败返回 null
  static Future<Map<String, dynamic>?> fetch(String url) async {
    try {
      final resp = await http
          .get(Uri.parse(normalizeUrl(url)), headers: _headers)
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode != 200) return null;
      return _parse(utf8.decode(resp.bodyBytes));
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic>? _parse(String html) {
    final info = <String, dynamic>{};

    // 书名 / 作者 / ISBN：ld+json 优先，og:title 兜底
    var title = '';
    var author = '';
    var isbn = '';
    final ld = firstMatchGroup(
        html,
        RegExp(
            r'<script[^>]*type="application/ld\+json"[^>]*>([\s\S]*?)</script>',
            caseSensitive: false));
    if (ld != null) {
      try {
        final data = jsonDecode(ld.trim());
        if (data is Map) {
          title = data['name']?.toString().trim() ?? '';
          final a = data['author'];
          if (a is Map) {
            author = a['name']?.toString().trim() ?? '';
          } else if (a is List) {
            author = a
                .map((e) => e is Map ? (e['name']?.toString() ?? '') : '$e')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .join('、');
          }
          isbn = data['isbn']?.toString().trim() ?? '';
        }
      } catch (_) {}
    }
    if (title.isEmpty) {
      title = unescapeHtml(firstMatchGroup(html,
              RegExp(r'<meta[^>]*property="og:title"[^>]*content="([^"]*)"', caseSensitive: false)) ??
          '');
    }
    if (title.isEmpty) return null;
    info['title'] = title;
    info['author'] = author;
    info['isbn'] = isbn;

    // 译者：详情页内嵌 JSON 的 translator 字段（并非每本书都有）
    info['translator'] = unescapeHtml(
        firstMatchGroup(html, RegExp(r'"translator":"([^"]*)"')) ?? '');

    // 封面（og:image 可直接 GET，无需 Referer）
    info['coverUrl'] = unescapeHtml(firstMatchGroup(html,
            RegExp(r'<meta[^>]*property="og:image"[^>]*content="([^"]*)"', caseSensitive: false)) ??
        '');

    // 简介（比 og:description 完整）
    final introHtml = firstMatchGroup(
        html,
        RegExp(r'<p[^>]*class="introDialog_content_intro_para"[^>]*>([\s\S]*?)</p>',
            caseSensitive: false));
    info['summary'] =
        introHtml == null ? '' : unescapeHtml(stripHtmlTags(introHtml)).trim();

    // 版权块：出版社 / 出版时间 / 字数 / 分类（并非每本书都有）
    final pub = <String, String>{};
    for (final m in RegExp(
            r'<div[^>]*class="introDialog_content_pub_line"[^>]*>([\s\S]*?)</div>',
            caseSensitive: false)
        .allMatches(html)) {
      final seg = m[1]!;
      final titleRe = RegExp(
          r'<span[^>]*class="introDialog_content_pub_title"[^>]*>([\s\S]*?)</span>',
          caseSensitive: false);
      final label = unescapeHtml(stripHtmlTags(firstMatchGroup(seg, titleRe) ?? '')).trim();
      final value = unescapeHtml(
              stripHtmlTags(seg.replaceFirst(titleRe, '')))
          .trim();
      if (label.isNotEmpty && value.isNotEmpty) pub[label] = value;
    }
    info['publisher'] = pub['出版社'] ?? '';
    info['releaseDate'] = normalizeDateToIso(pub['出版时间'] ?? '');
    info['wordCount'] = _parseCount(pub['字数'] ?? '');
    info['genres'] = _normalizeGenres(pub['分类'] ?? '');

    // 推荐值（百分制，只用于预览展示，不写入 rating）
    info['recommend'] = firstMatchGroup(
            html,
            RegExp(r'class="book_ratings_header"[\s\S]*?<span>\s*([\d.]+)\s*%',
                caseSensitive: false)) ??
        '';

    // 目录（同一次 GET 从 SSR state 获取，无需额外请求）
    info['chapters'] = _parseChapters(html);

    return info;
  }
}
