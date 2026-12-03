import 'dart:convert';

import 'package:http/http.dart' as http;

import '../utils/server_config.dart';

class QuickAddCloudRule {
  const QuickAddCloudRule({
    required this.name,
    required this.urlPattern,
    required this.script,
  });

  final String name;
  final RegExp urlPattern;
  final String script;

  bool matches(String url) => urlPattern.hasMatch(url);
}

/// 从服务端实时获取快捷添加的 URL 匹配规则，不做持久化或跨页面缓存。
///
/// 每次打开快捷添加页面都会重新请求；同一个页面内正在进行的请求只复用
/// Future，避免重复网络请求，页面退出后结果不会保留到下一次使用。
class QuickAddRuleService {
  QuickAddRuleService({
    http.Client? client,
    String apiUrl = ServerConfig.quickAddRulesUrl,
    Duration timeout = const Duration(seconds: 3),
  })  : _client = client ?? http.Client(),
        _apiUrl = apiUrl,
        _timeout = timeout;

  static final QuickAddRuleService instance = QuickAddRuleService();

  static const int _maxScriptLength = 64 * 1024;
  static const int _maxResponseLength = 256 * 1024;
  static const int _maxRules = 50;

  final http.Client _client;
  final String _apiUrl;
  final Duration _timeout;

  Future<List<QuickAddCloudRule>>? _loadingRules;

  Future<List<QuickAddCloudRule>> prefetch() => _ensureRules();

  /// 根据用户粘贴的原始链接返回所有匹配规则，保持后台配置顺序。
  Future<List<QuickAddCloudRule>> getMatchingRules(String inputUrl) async {
    final rules = await _ensureRules();
    return rules
        .where((rule) => rule.matches(inputUrl))
        .toList(growable: false);
  }

  /// 强制重新请求服务端，并返回当前链接的最新匹配规则。
  Future<List<QuickAddCloudRule>> refreshMatchingRules(String inputUrl) {
    _loadingRules = null;
    return getMatchingRules(inputUrl);
  }

  /// 清除当前请求状态；下次读取会重新请求。
  void invalidate() {
    _loadingRules = null;
  }

  Future<List<QuickAddCloudRule>> _ensureRules() {
    return _loadingRules ??= _fetchRules();
  }

  Future<List<QuickAddCloudRule>> _fetchRules() async {
    try {
      final response = await _client.get(Uri.parse(_apiUrl)).timeout(_timeout);
      if (response.statusCode != 200 ||
          response.bodyBytes.length > _maxResponseLength) {
        return const [];
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map || decoded['code'] != 0) return const [];
      final data = decoded['data'];
      if (data is! Map || data['schema_version'] != 4) return const [];
      final rawRules = data['rules'];
      if (rawRules is! List || rawRules.length > _maxRules) return const [];

      final rules = <QuickAddCloudRule>[];
      for (final raw in rawRules) {
        if (raw is! Map) continue;
        final name = raw['name'];
        final pattern = raw['url_pattern'];
        final script = raw['script'];
        if (name is! String ||
            name.trim().isEmpty ||
            pattern is! String ||
            pattern.trim().isEmpty ||
            script is! String ||
            script.trim().isEmpty ||
            script.length > _maxScriptLength) {
          continue;
        }
        try {
          rules.add(QuickAddCloudRule(
            name: name.trim(),
            urlPattern: RegExp(pattern),
            script: script,
          ));
        } on FormatException {
          // 单条规则无效时跳过，其余规则仍可使用。
        }
      }
      return rules;
    } catch (_) {
      return const [];
    }
  }
}
