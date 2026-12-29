import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class S3BackupException implements Exception {
  const S3BackupException(this.message,
      {this.notFound = false, this.accessDenied = false});
  final String message;
  final bool notFound;
  final bool accessDenied;

  @override
  String toString() => message;
}

class S3Config {
  const S3Config({
    required this.endpoint,
    required this.bucket,
    required this.region,
    required this.accessKey,
    required this.secretKey,
    this.prefix = 'mooknote/backups/',
    this.pathStyle = true,
  });

  final String endpoint;
  final String bucket;
  final String region;
  final String accessKey;
  final String secretKey;
  final String prefix;
  final bool pathStyle;

  String get normalizedPrefix {
    final value = prefix.trim().replaceAll(RegExp(r'^/+|/+$'), '');
    return value.isEmpty ? '' : '$value/';
  }

  bool get usesHttp => Uri.tryParse(endpoint)?.scheme == 'http';

  /// MinIO 等服务通常不要求 Region；显式给默认签名区域，避免额外查询。
  String get signingRegion =>
      region.trim().isEmpty ? 'us-east-1' : region.trim();

  void validate() {
    final uri = Uri.tryParse(endpoint);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.port < 1 ||
        uri.port > 65535) {
      throw const S3BackupException('请输入 HTTP 或 HTTPS 服务地址，不含桶名路径、查询参数或账号');
    }
    if (!RegExp(r'^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$').hasMatch(bucket) ||
        bucket.contains('..') ||
        RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(bucket)) {
      throw const S3BackupException('请输入有效的存储桶名称（3–63 位小写字母、数字、点或短横线）');
    }
    if (accessKey.trim().isEmpty || secretKey.isEmpty) {
      throw const S3BackupException('请填写 Access Key ID 和 Secret Access Key');
    }
    if (prefix.contains('\\') ||
        prefix.split('/').any((part) => part == '..' || part == '.') ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(prefix) ||
        utf8.encode(normalizedPrefix).length > 800) {
      throw const S3BackupException('备份目录无效，请使用普通目录名和正斜杠');
    }
  }

  Map<String, dynamic> toJson() => {
        'endpoint': endpoint,
        'bucket': bucket,
        'region': region,
        'accessKey': accessKey,
        'secretKey': secretKey,
        'prefix': normalizedPrefix,
        'pathStyle': pathStyle,
      };

  factory S3Config.fromJson(Map<String, dynamic> json) => S3Config(
        endpoint: json['endpoint'] as String,
        bucket: json['bucket'] as String,
        region: json['region'] as String,
        accessKey: json['accessKey'] as String,
        secretKey: json['secretKey'] as String,
        prefix: json['prefix'] as String,
        pathStyle: json['pathStyle'] as bool,
      );
}

/// 整份配置一次安全写入，避免 Endpoint 与密钥分别写入造成配对不一致。
/// 不使用 SharedPreferences，因此不会被 ZIP 备份或恢复收集。
class S3ConfigStore {
  static const storageKey = 's3_backup_config_v1';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<S3Config?> load() async {
    try {
      final value = await _storage.read(key: storageKey);
      if (value == null) return null;
      final config =
          S3Config.fromJson(jsonDecode(value) as Map<String, dynamic>);
      config.validate();
      return config;
    } catch (_) {
      throw const S3BackupException('无法读取安全存储，请清除 S3 配置后重新填写');
    }
  }

  Future<void> save(S3Config config) async {
    config.validate();
    try {
      await _storage.write(key: storageKey, value: jsonEncode(config.toJson()));
    } catch (_) {
      throw const S3BackupException('无法保存到安全存储，配置未保存');
    }
  }

  Future<void> clear() async {
    try {
      await _storage.delete(key: storageKey);
    } catch (_) {
      throw const S3BackupException('无法清除安全存储，请重试');
    }
  }
}
