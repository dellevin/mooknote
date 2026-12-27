import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../database_helper.dart';

/// 批量写入条目
class BangumiNameEntry {
  final int bgmId;
  final String? name;
  final String nameCn;

  const BangumiNameEntry(this.bgmId, {this.name, required this.nameCn});
}

/// Bangumi 译名缓存 DAO —— 条目 / 角色 / 人物的中文名
/// 仅本地：不在备份、云同步、局域网同步的显式表清单内
class BangumiNameCacheDao {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  /// 单条读取；无记录返回 null
  Future<String?> getName(String kind, int bgmId) async {
    try {
      final db = await _dbHelper.database;
      final rows = await db.query(
        'bangumi_name_cache',
        columns: ['name_cn'],
        where: 'kind = ? AND bgm_id = ?',
        whereArgs: [kind, bgmId],
      );
      if (rows.isEmpty) return null;
      final cn = (rows.first['name_cn'] as String?) ?? '';
      return cn.isEmpty ? null : cn;
    } catch (e) {
      debugPrint('[BangumiNameCacheDao] getName error: $e');
      return null;
    }
  }

  /// 批量读取：bgm_id → 中文名（空值不会出现在结果中）
  Future<Map<int, String>> getBatch(String kind, Iterable<int> bgmIds) async {
    final ids = bgmIds.toSet().toList();
    if (ids.isEmpty) return const {};
    try {
      final db = await _dbHelper.database;
      final placeholders = List.filled(ids.length, '?').join(',');
      final rows = await db.rawQuery(
        'SELECT bgm_id, name_cn FROM bangumi_name_cache '
        'WHERE kind = ? AND bgm_id IN ($placeholders)',
        [kind, ...ids],
      );
      return {
        for (final row in rows)
          if (((row['name_cn'] as String?) ?? '').isNotEmpty)
            (row['bgm_id'] as num).toInt(): row['name_cn'] as String,
      };
    } catch (e) {
      debugPrint('[BangumiNameCacheDao] getBatch error: $e');
      return const {};
    }
  }

  /// 写入（空中文名直接跳过，不缓存空值）
  Future<void> put(
    String kind,
    int bgmId, {
    String? name,
    String? nameCn,
  }) async {
    final cn = (nameCn ?? '').trim();
    if (cn.isEmpty) return;
    try {
      final db = await _dbHelper.database;
      await db.insert(
        'bangumi_name_cache',
        {
          'bgm_id': bgmId,
          'kind': kind,
          'name': (name ?? '').trim(),
          'name_cn': cn,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      debugPrint('[BangumiNameCacheDao] put error: $e');
    }
  }

  /// 批量写入（过滤空中文名，单事务）
  Future<void> putBatch(String kind, Iterable<BangumiNameEntry> entries) async {
    final rows = [
      for (final entry in entries)
        if (entry.nameCn.trim().isNotEmpty) entry,
    ];
    if (rows.isEmpty) return;
    try {
      final db = await _dbHelper.database;
      final now = DateTime.now().millisecondsSinceEpoch;
      await db.transaction((txn) async {
        for (final entry in rows) {
          await txn.insert(
            'bangumi_name_cache',
            {
              'bgm_id': entry.bgmId,
              'kind': kind,
              'name': (entry.name ?? '').trim(),
              'name_cn': entry.nameCn.trim(),
              'updated_at': now,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      });
    } catch (e) {
      debugPrint('[BangumiNameCacheDao] putBatch error: $e');
    }
  }

  /// 缓存条数（缓存清理页展示）
  Future<int> count() async {
    try {
      final db = await _dbHelper.database;
      final rows =
          await db.rawQuery('SELECT COUNT(*) AS count FROM bangumi_name_cache');
      return (rows.first['count'] as num?)?.toInt() ?? 0;
    } catch (e) {
      debugPrint('[BangumiNameCacheDao] count error: $e');
      return 0;
    }
  }

  /// 清空缓存，返回删除行数
  Future<int> clear() async {
    final db = await _dbHelper.database;
    return db.delete('bangumi_name_cache');
  }
}
