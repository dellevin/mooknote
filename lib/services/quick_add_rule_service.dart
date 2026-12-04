import 'dart:convert';

import 'package:http/http.dart' as http;

import '../utils/server_config.dart';

class QuickAddCloudRule {
  const QuickAddCloudRule({
    required this.name,
    required this.script,
  });

  final String name;
  final String script;
}

/// 从服务端实时获取快捷添加的云端解析规则，不做持久化或跨页面缓存。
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

  /// 返回所有云端规则，保持后台配置顺序。
  Future<List<QuickAddCloudRule>> getRules() => _ensureRules();

  /// 强制重新请求服务端，并返回最新规则。
  Future<List<QuickAddCloudRule>> refreshRules() {
    _loadingRules = null;
    return getRules();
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
      if (data is! Map || data['schema_version'] != 5) return const [];
      final rawRules = data['rules'];
      if (rawRules is! List || rawRules.length > _maxRules) return const [];

      final rules = <QuickAddCloudRule>[];
      for (final raw in rawRules) {
        if (raw is! Map) continue;
        final name = raw['name'];
        final script = raw['script'];
        if (name is! String ||
            name.trim().isEmpty ||
            script is! String ||
            script.trim().isEmpty ||
            script.length > _maxScriptLength) {
          continue;
        }
        rules.add(QuickAddCloudRule(
          name: name.trim(),
          script: script,
        ));
      }
      return rules;
    } catch (_) {
      return const [];
    }
  }
}
