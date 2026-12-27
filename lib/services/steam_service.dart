import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../utils/image_path_helper.dart';
import '../utils/steam_parser.dart';
import 'api_proxy_client.dart';

/// 网络不通 / 请求失败
class SteamNetworkException implements Exception {}

/// Steam 搜索结果条目（解析自 search/results 的结果行 HTML）
class SteamSearchItem {
  const SteamSearchItem({
    required this.appid,
    required this.title,
    this.releaseText = '',
    this.reviewLabel = '',
    this.reviewPercent,
    this.priceText = '',
    this.platforms = const [],
    this.imageUrl = '',
  });

  final int appid;
  final String title;

  /// 原始发售文案，如「2022 年 2 月 24 日」「即将推出」
  final String releaseText;

  /// 好评率评级词，如「特别好评」（简体中文评测口径）
  final String reviewLabel;

  /// 好评率百分比（0-100），无评测时为 null
  final int? reviewPercent;

  /// 价格文案，如「¥ 193.70」「免费」；无价格为空
  final String priceText;

  final List<String> platforms;

  /// 搜索结果行的胶囊图（新上架游戏可能没有 library 竖图，用作回退）
  final String imageUrl;

  /// 竖版封面（300×450）
  String get coverUrl => SteamGameParser.libraryCoverUrl(appid, retina: false);
}

class SteamSearchResult {
  const SteamSearchResult({required this.items, required this.total});

  final List<SteamSearchItem> items;

  /// 服务端匹配总数
  final int total;
}

/// Steam 商店搜索服务：免登录、免 key，搜索 / 联想 / 详情 / 封面下载
class SteamService {
  SteamService._();
  static final SteamService instance = SteamService._();

  static const String _storeBase = 'https://store.steampowered.com';

  /// 结果页每页条数（服务端 start 需按此对齐）
  static const int pageSize = 50;

  static const Map<String, String> _headers = {
    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
        'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
    'Accept-Language': 'zh-CN,zh;q=0.9',
    'Referer': 'https://store.steampowered.com/',
  };

  String _proxy = '';
  http.Client _client = http.Client();

  /// 用已保存的代理配置服务（空=直连）
  void configure({String proxy = ''}) {
    if (proxy == _proxy) return;
    _proxy = proxy;
    _client.close();
    _client = buildProxyClient(proxy);
  }

  // ── 搜索 ──────────────────────────────────────────────

  /// 全量搜索：start 按 [pageSize] 对齐，返回 [{items}, total]
  Future<SteamSearchResult> searchResults(String keyword, {int start = 0}) async {
    final uri = Uri.parse(
      '$_storeBase/search/results/?query&start=$start&count=$pageSize'
      '&term=${Uri.encodeQueryComponent(keyword)}&infinite=1&l=schinese&cc=CN',
    );
    http.Response resp;
    try {
      resp = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      throw SteamNetworkException();
    }
    if (resp.statusCode != 200) throw SteamNetworkException();
    try {
      final json = jsonDecode(utf8.decode(resp.bodyBytes));
      if (json is! Map) throw SteamNetworkException();
      final success = json['success'];
      if (success != 1 && success != true) throw SteamNetworkException();
      final items = _parseRows((json['results_html'] ?? '').toString());
      final total = int.tryParse('${json['total_count']}') ?? items.length;
      return SteamSearchResult(items: items, total: total);
    } on SteamNetworkException {
      rethrow;
    } catch (_) {
      throw SteamNetworkException();
    }
  }

  /// 输入联想：服务端硬上限 10 条，无翻页
  Future<List<String>> storeSearch(String keyword) async {
    final uri = Uri.parse('$_storeBase/api/storesearch/'
        '?term=${Uri.encodeQueryComponent(keyword)}&l=schinese&cc=CN');
    try {
      final resp = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) return const [];
      final json = jsonDecode(utf8.decode(resp.bodyBytes));
      if (json is! Map) return const [];
      return ((json['items'] as List?) ?? const [])
          .whereType<Map>()
          .where((m) => m['type'] == 'app')
          .map((m) => (m['name'] ?? '').toString().trim())
          .where((s) => s.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// 游戏详情：成功返回 data 字段；appid 不存在 / 下架返回 null
  Future<Map<String, dynamic>?> appDetails(int appid) async {
    final uri =
        Uri.parse('$_storeBase/api/appdetails?appids=$appid&l=schinese&cc=CN');
    http.Response resp;
    try {
      resp = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      throw SteamNetworkException();
    }
    if (resp.statusCode != 200) throw SteamNetworkException();
    try {
      final json = jsonDecode(utf8.decode(resp.bodyBytes));
      final entry = json is Map ? json['$appid'] : null;
      if (entry is! Map || entry['success'] != true) return null;
      final data = entry['data'];
      return data is Map ? Map<String, dynamic>.from(data) : null;
    } catch (_) {
      throw SteamNetworkException();
    }
  }

  // ── 封面 ──────────────────────────────────────────────

  /// 下载封面到本地游戏封面目录：
  /// 竖图 600×900 → 竖图 300×450 → header 横图（DLC / 工具类没有竖图）
  Future<String?> downloadCover(
      int appid, String headerUrl, String gameId) async {
    for (final url in SteamGameParser.coverCandidates(appid, headerUrl)) {
      final path = await _downloadCover(url, gameId);
      if (path != null) return path;
    }
    return null;
  }

  Future<String?> _downloadCover(String url, String gameId) async {
    try {
      final resp = await _client
          .get(Uri.parse(url), headers: _headers)
          .timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200) return null;
      final contentType = resp.headers['content-type'];
      if (contentType != null && !contentType.startsWith('image/')) return null;

      final fileName = 'cover_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final targetPath =
          await ImagePathHelper.instance.getGameCoverPath(gameId, fileName);
      await ImagePathHelper.instance.ensureDirExists(p.dirname(targetPath));
      await File(targetPath).writeAsBytes(resp.bodyBytes);
      return targetPath;
    } catch (e) {
      debugPrint('Steam 封面下载失败: $e');
      return null;
    }
  }

  /// 测试代理连通性：拿到一条搜索结果即视为成功
  static Future<bool> testConnection(String proxy) async {
    final client = buildProxyClient(proxy);
    try {
      final resp = await client
          .get(
            Uri.parse('$_storeBase/search/results/?query&start=0&count=1'
                '&term=elden&infinite=1&l=schinese&cc=CN'),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode != 200) return false;
      final json = jsonDecode(utf8.decode(resp.bodyBytes));
      return json is Map && (json['success'] == 1 || json['success'] == true);
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  // ── 解析 ──────────────────────────────────────────────

  static List<SteamSearchItem> _parseRows(String html) {
    final items = <SteamSearchItem>[];
    final anchorRe = RegExp(r'<a\s([^>]*)>([\s\S]*?)</a>');
    for (final m in anchorRe.allMatches(html)) {
      final attrs = m[1] ?? '';
      if (!attrs.contains('search_result_row')) continue;
      final appid = int.tryParse(
          RegExp(r'data-ds-appid="(\d+)"').firstMatch(attrs)?[1] ?? '');
      if (appid == null) continue;
      final body = m[2] ?? '';

      final title = SteamGameParser.cleanText(
          RegExp(r'class="title">([\s\S]*?)</span>').firstMatch(body)?[1]);
      if (title.isEmpty) continue;

      final releaseText = _collapse(SteamGameParser.cleanText(
          RegExp(r'class="search_released[^"]*">([\s\S]*?)</div>')
              .firstMatch(body)?[1]));

      final review = _parseReview(body);

      // 免费 / 未发售条目可能没有价格块
      final priceMatches =
          RegExp(r'class="discount_final_price[^"]*">([\s\S]*?)</div>')
              .allMatches(body)
              .toList();
      final priceText = priceMatches.isEmpty
          ? ''
          : _collapse(SteamGameParser.cleanText(priceMatches.last[1]));

      final imageUrl = SteamGameParser.unescapeHtml(
          RegExp(r'<img\s+src="([^"]+)"').firstMatch(body)?[1] ?? '');

      items.add(SteamSearchItem(
        appid: appid,
        title: title,
        releaseText: releaseText,
        reviewLabel: review.$1,
        reviewPercent: review.$2,
        priceText: priceText,
        platforms: [
          if (body.contains('platform_img win')) 'Windows',
          if (body.contains('platform_img mac')) 'macOS',
          if (body.contains('platform_img linux')) 'SteamOS + Linux',
        ],
        imageUrl: imageUrl,
      ));
    }
    return items;
  }

  /// data-tooltip-html → (评级词, 好评率)
  static (String, int?) _parseReview(String body) {
    final tooltip =
        RegExp(r'data-tooltip-html="([^"]*)"').firstMatch(body)?[1];
    if (tooltip == null || tooltip.isEmpty) return ('', null);
    final parts = SteamGameParser.unescapeHtml(tooltip)
        .split(RegExp(r'<br\s*/?>'))
        .map(SteamGameParser.cleanText)
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.isEmpty) return ('', null);
    final percentRe = RegExp(r'(\d+)\s*%');
    final detail = parts.length > 1 ? parts[1] : parts[0];
    return (parts[0], int.tryParse(percentRe.firstMatch(detail)?[1] ?? ''));
  }

  static String _collapse(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
}
