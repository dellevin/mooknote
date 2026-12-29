import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import '../../../data/database_helper.dart';

/// sync_meta 表 KV 存取（v2 增量同步）。
/// WebDAV 沿用原始 key；其他渠道使用稳定的独立命名空间。
class SyncMetaStore {
  static const String manifestVersion = 'inc2_manifest_v';
  static const String seenChunks = 'inc2_seen_chunks';
  static const String imageMap = 'inc2_image_map';
  static const String pushAfter = 'inc2_push_after';
  static const String appliedDeltas = 'inc2_applied_deltas';
  static const String lastSync = 'inc_last_sync';

  final String _namespace;

  const SyncMetaStore.legacy() : _namespace = '';

  factory SyncMetaStore.forChannel(String channel) {
    final digest =
        sha256.convert(utf8.encode(channel)).toString().substring(0, 24);
    return SyncMetaStore._('ch_$digest:');
  }

  const SyncMetaStore._(this._namespace);

  String _key(String key) => '$_namespace$key';

  Future<String?> get(String key) async {
    final db = await DatabaseHelper.instance.database;
    final rows =
        await db.query('sync_meta', where: 'key = ?', whereArgs: [_key(key)]);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> set(String key, String value) async {
    final db = await DatabaseHelper.instance.database;
    await db.insert(
      'sync_meta',
      {'key': _key(key), 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> delete(String key) async {
    final db = await DatabaseHelper.instance.database;
    await db.delete('sync_meta', where: 'key = ?', whereArgs: [_key(key)]);
  }

  Future<int?> getInt(String key) async {
    final value = await get(key);
    return value == null ? null : int.tryParse(value);
  }

  Future<Set<String>> getSeenChunks() async {
    final value = await get(seenChunks);
    if (value == null) return {};
    return (jsonDecode(value) as List).map((e) => e as String).toSet();
  }

  Future<void> setSeenChunks(Set<String> hashes) async {
    await set(seenChunks, jsonEncode(hashes.toList()));
  }

  Future<Map<String, String>> getImageMap() async {
    final value = await get(imageMap);
    if (value == null) return {};
    return (jsonDecode(value) as Map<String, dynamic>)
        .map((k, e) => MapEntry(k, e as String));
  }

  Future<void> setImageMap(Map<String, String> map) async {
    await set(imageMap, jsonEncode(map));
  }

  Future<Set<String>> getAppliedDeltas() async {
    final value = await get(appliedDeltas);
    if (value == null) return {};
    return (jsonDecode(value) as List).map((e) => e as String).toSet();
  }

  Future<void> setAppliedDeltas(Set<String> names) async {
    await set(appliedDeltas, jsonEncode(names.toList()));
  }

  /// 完整备份覆盖数据库后，所有渠道的推送水位都必须失效。
  static Future<void> clearPushAfterAfterRestore() async {
    final db = await DatabaseHelper.instance.database;
    await db.delete(
      'sync_meta',
      where: 'key = ? OR key LIKE ?',
      whereArgs: [pushAfter, '%:$pushAfter'],
    );
  }
}
