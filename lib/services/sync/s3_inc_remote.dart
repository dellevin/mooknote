import 'dart:convert';
import 'dart:typed_data';

import 'incremental/inc_protocol.dart';
import 'incremental/inc_remote_store.dart';
import 's3_backup_service.dart';
import 's3_config_store.dart';

/// 复用 S3BackupService 的签名、错误映射和连接管理。
/// 对象布局：<prefix>/inc2/{manifest.json,blobs,delta}。
class S3IncRemote implements IncRemoteStore {
  S3IncRemote(this._config, {S3BackupService? service})
      : _service = service ?? S3BackupService();

  final S3Config _config;
  final S3BackupService _service;

  static Uint8List _jsonBytes(Object value) =>
      Uint8List.fromList(utf8.encode(jsonEncode(value)));

  @override
  Future<Manifest?> getManifest() async {
    // 先用 HEAD 判断：部分服务对 GET 404 返回空或非 XML 正文，minio 会解析失败。
    if (!await _service.incObjectExists(_config, 'manifest.json')) return null;
    final bytes = await _service.getIncObject(_config, 'manifest.json');
    if (bytes == null) return null;
    try {
      return Manifest.fromJson(
          jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>);
    } catch (_) {
      throw const S3BackupException('增量清单解析失败，请检查 S3 中的备份数据');
    }
  }

  @override
  Future<bool> putManifest(Manifest manifest) async {
    await _service.putIncObject(_config, 'manifest.json',
        _jsonBytes(manifest.toJson()), 'application/json');
    return true;
  }

  @override
  Future<List<String>> listDeltaNames() => _service.listIncDeltaNames(_config);

  @override
  Future<DeltaFile?> getDelta(String name) async {
    final bytes = await _service.getIncObject(_config, 'delta/$name');
    if (bytes == null) return null;
    try {
      return DeltaFile.fromJson(
          jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> putDelta(String name, DeltaFile delta) async {
    await _service.putIncObject(
        _config, 'delta/$name', _jsonBytes(delta.toJson()), 'application/json');
    return true;
  }

  @override
  Future<bool> blobExists(String hash) =>
      _service.incObjectExists(_config, 'blobs/$hash');

  @override
  Future<Uint8List?> getBlob(String hash) =>
      _service.getIncObject(_config, 'blobs/$hash');

  @override
  Future<bool> putBlob(String hash, Uint8List bytes) async {
    if (await blobExists(hash)) return true;
    return uploadBlob(hash, bytes);
  }

  @override
  Future<bool> uploadBlob(String hash, Uint8List bytes) async {
    await _service.putIncObject(
        _config, 'blobs/$hash', bytes, 'application/octet-stream');
    return true;
  }

  @override
  Future<void> deleteDelta(String name) =>
      _service.deleteIncDelta(_config, name);

  @override
  void close() {}
}
