import 'dart:typed_data';

import 'inc_protocol.dart';

/// 增量同步所需的最小远端存储契约。
/// WebDAV 与 S3 各自实现，同步引擎不依赖具体协议。
abstract interface class IncRemoteStore {
  Future<Manifest?> getManifest();
  Future<bool> putManifest(Manifest manifest);
  Future<List<String>?> listDeltaNames();
  Future<DeltaFile?> getDelta(String name);
  Future<bool> putDelta(String name, DeltaFile delta);
  Future<bool> blobExists(String hash);
  Future<Uint8List?> getBlob(String hash);
  Future<bool> putBlob(String hash, Uint8List bytes);
  Future<bool> uploadBlob(String hash, Uint8List bytes);
  Future<void> deleteDelta(String name);
  void close();
}
