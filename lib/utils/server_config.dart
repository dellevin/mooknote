import 'package:flutter/foundation.dart';

/// 服务端地址配置。
///
/// 构建时通过 --dart-define-from-file=config/<environment>.json 注入；
/// 未传配置文件时保留开发/生产模式默认值，兼容现有启动命令。
class ServerConfig {
  ServerConfig._();

  static const String _developmentBaseUrl = 'http://192.168.31.48:27047';
  static const String _productionBaseUrl = 'https://api.mooknote.iletter.top';
  static const String _defaultVipBaseUrl = 'http://vipapi.mooknote.iletter.top';

  static const String baseUrl = String.fromEnvironment(
    'MOOKNOTE_BASE_URL',
    defaultValue: kDebugMode ? _developmentBaseUrl : _productionBaseUrl,
  );
  static const String apiBase = '$baseUrl/api';

  // 分享环境可独立切换：release 测试包仍可用 --dart-define=MOOKNOTE_ENV=test。
  static const String shareEnvironment = String.fromEnvironment(
    'MOOKNOTE_ENV',
    defaultValue: kDebugMode ? 'test' : 'production',
  );
  static const bool isTestShareEnvironment = shareEnvironment == 'test';
  static const String _testShareBaseUrl = _developmentBaseUrl;
  static const String _productionShareBaseUrl = _productionBaseUrl;
  static const String shareWebBase = String.fromEnvironment(
    'MOOKNOTE_SHARE_BASE_URL',
    defaultValue:
        isTestShareEnvironment ? _testShareBaseUrl : _productionShareBaseUrl,
  );
  static const String movieShareApiBase = '$shareWebBase/api';
  static const String productionShareWebBase = _productionShareBaseUrl;

  static String sharePageUrl(String shareId) => '$shareWebBase/s/$shareId';

  /// 类型 SVG 图标清单和快捷添加规则均沿主 API 来源加载。
  static const String genreIconsUrl = '$apiBase/genre-icons';
  static const String quickAddRulesUrl = '$apiBase/quick-add/rules';

  static const String vipBaseUrl = String.fromEnvironment(
    'MOOKNOTE_VIP_BASE_URL',
    defaultValue: _defaultVipBaseUrl,
  );

  /// 服务器云同步与 VIP 服务同源，context-path 固定为 /api。
  static const String cloudApiBase = '$vipBaseUrl/api';
}
