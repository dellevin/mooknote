import 'package:sqflite/sqflite.dart';

import '../../../data/database_helper.dart';
import 'sync_identity.dart';

/// 增量同步墓碑：全局保存删除内容，各渠道分别跟踪推送与基线压缩状态。
class SyncTombstones {
  static const _stateTable = 'sync_tombstone_state';

  static Future<void> _resetChannelStates(
    DatabaseExecutor db,
    String entityType,
    String entityId,
  ) async {
    await db.delete(
      _stateTable,
      where: 'entity_id = ? AND entity_type = ?',
      whereArgs: [entityId, entityType],
    );
  }

  /// 记录一次彻底删除。可传入 [executor]（通常是事务），使墓碑与删除操作同事务原子提交。
  static Future<void> record(String entityType, String entityId,
      [DatabaseExecutor? executor]) async {
    try {
      final db = executor ?? await DatabaseHelper.instance.database;
      final clientId = await SyncIdentity.clientId();
      await db.insert(
        'sync_tombstones',
        {
          'entity_id': entityId,
          'entity_type': entityType,
          'deleted_at': DateTime.now().toUtc().toIso8601String(),
          'client_id': clientId,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      // 同 ID 再次删除时，所有渠道都要重新推送新的删除时间。
      await _resetChannelStates(db, entityType, entityId);
    } catch (_) {
      // 墓碑写入失败不应阻塞删除本身
    }
  }

  static Future<List<Map<String, dynamic>>> _forChannel(
    String channel, {
    required bool pendingOnly,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final pushedCondition = pendingOnly ? 'AND COALESCE(s.pushed, 0) = 0' : '';
    return db.rawQuery('''
      SELECT t.* FROM sync_tombstones t
      LEFT JOIN $_stateTable s
        ON s.entity_type = t.entity_type
       AND s.entity_id = t.entity_id
       AND s.channel = ?
      WHERE COALESCE(s.cleared, 0) = 0 $pushedCondition
    ''', [channel]);
  }

  /// 拉取当前渠道待推送的墓碑。
  static Future<List<Map<String, dynamic>>> takePending(
      [String channel = 'webdav']) {
    return _forChannel(channel, pendingOnly: true);
  }

  /// 推送成功后标记当前渠道已推送。记录保留，待压实嵌入 manifest。
  static Future<void> markPushed(
      String channel, List<Map<String, dynamic>> rows) async {
    final db = await DatabaseHelper.instance.database;
    for (final row in rows) {
      await db.insert(
        _stateTable,
        {
          'channel': channel,
          'entity_id': row['entity_id'],
          'entity_type': row['entity_type'],
          'pushed': 1,
          'cleared': 0,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  /// 当前渠道尚未嵌入 manifest 的全部墓碑。
  static Future<List<Map<String, dynamic>>> all([String channel = 'webdav']) {
    return _forChannel(channel, pendingOnly: false);
  }

  /// 当前渠道已嵌入 manifest；不能删除全局记录，其他渠道可能仍需要它。
  static Future<void> clearEmbedded(
      String channel, List<Map<String, dynamic>> rows) async {
    final db = await DatabaseHelper.instance.database;
    for (final row in rows) {
      await db.insert(
        _stateTable,
        {
          'channel': channel,
          'entity_id': row['entity_id'],
          'entity_type': row['entity_type'],
          'pushed': 1,
          'cleared': 1,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  /// 应用远程删除时本地落墓碑，防止被旧快照/旧 delta 复活；
  /// 已存在时保留删除时间更新的一方（同 ID 可能重建后再次被删除）。
  static Future<void> recordRemote(
    String entityType,
    String entityId,
    String deletedAt,
    String clientId,
  ) async {
    final db = await DatabaseHelper.instance.database;
    final existing = await db.query(
      'sync_tombstones',
      where: 'entity_id = ? AND entity_type = ?',
      whereArgs: [entityId, entityType],
    );
    if (existing.isNotEmpty) {
      final existingTs = existing.first['deleted_at'] as String?;
      if (existingTs != null && existingTs.compareTo(deletedAt) >= 0) return;
      await db.update(
        'sync_tombstones',
        {'deleted_at': deletedAt, 'client_id': clientId, 'pushed': 0},
        where: 'entity_id = ? AND entity_type = ?',
        whereArgs: [entityId, entityType],
      );
    } else {
      await db.insert('sync_tombstones', {
        'entity_id': entityId,
        'entity_type': entityType,
        'deleted_at': deletedAt,
        'client_id': clientId,
      });
    }
    await _resetChannelStates(db, entityType, entityId);
  }

  static Future<bool> isDeleted(String entityType, String entityId) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'sync_tombstones',
      where: 'entity_id = ? AND entity_type = ?',
      whereArgs: [entityId, entityType],
    );
    return rows.isNotEmpty;
  }
}
