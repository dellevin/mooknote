import 'package:flutter/foundation.dart';

/// 服务端地址配置
class ServerConfig {
  ServerConfig._();

  static const String baseUrl = kDebugMode
      ? 'http://192.168.31.48:27047'
      : 'http://api.mooknote.iletter.top';

  static const String apiBase = '$baseUrl/api';

  // 分享环境独立于其他接口：release 测试包可用 --dart-define=MOOKNOTE_ENV=test。
  static const String shareEnvironment = String.fromEnvironment(
    'MOOKNOTE_ENV',
    defaultValue: kDebugMode ? 'test' : 'production',
  );
  static const bool isTestShareEnvironment = shareEnvironment == 'test';
  static const String _testShareBaseUrl = 'http://192.168.31.48:27047';
  static const String _productionShareBaseUrl =
      'https://api.mooknote.iletter.top';

  static const String movieShareApiBase = isTestShareEnvironment
      ? '$_testShareBaseUrl/api'
      : '$_productionShareBaseUrl/api';
  static const String shareWebBase =
      isTestShareEnvironment ? _testShareBaseUrl : _productionShareBaseUrl;
  static const String productionShareWebBase = _productionShareBaseUrl;

  static String sharePageUrl(String shareId) => '$shareWebBase/s/$shareId';

  /// 类型 SVG 图标清单。生产环境使用 HTTPS，图标资源沿同一来源加载。
  static const String genreIconsUrl = kDebugMode
      ? '$apiBase/genre-icons'
      : 'https://api.mooknote.iletter.top/api/genre-icons';

  /// 快捷添加解析规则。生产环境必须使用 HTTPS，规则会作为 JavaScript 执行。
  static const String quickAddRulesUrl = kDebugMode
      ? '$apiBase/quick-add/rules'
      : 'https://api.mooknote.iletter.top/api/quick-add/rules';

  static const String vipBaseUrl = kDebugMode
      ? 'http://vipapi.mooknote.iletter.top'
      // ? 'http://192.168.31.48:8081'
      : 'http://vipapi.mooknote.iletter.top';

  /// 服务器云同步（my_sys api 模块，context-path 为 /api）
  static const String cloudApiBase = 'http://vipapi.mooknote.iletter.top/api';
//   static const String cloudApiBase = kDebugMode
//       ? 'http://192.168.31.48:8082/api'
//       : 'http://vipapi.mooknote.iletter.top/api';
}
