import 'package:flutter/foundation.dart';
import '../database_helper.dart';
import '../../models/data_models.dart';

/// 游戏关卡记录数据访问对象
class GameLevelDao {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<T> _wrap<T>(String op, Future<T> Function() fn) async {
    try {
      return await fn();
    } catch (e) {
      debugPrint('[GameLevelDao] $op error: $e');
      rethrow;
    }
  }

  /// 获取某游戏的全部关卡（按关卡号升序）
  Future<List<GameLevel>> getLevelsByGameId(String gameId) => _wrap('getLevelsByGameId', () async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'game_levels',
      where: 'game_id = ? AND is_deleted = 0',
      whereArgs: [gameId],
      orderBy: 'level_no ASC',
    );
    return maps.map((m) => GameLevel.fromJson(m)).toList();
  });

  Future<GameLevel?> getLevelById(String id) => _wrap('getLevelById', () async {
    final db = await _dbHelper.database;
    final maps = await db.query('game_levels', where: 'id = ? AND is_deleted = 0', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return GameLevel.fromJson(maps.first);
  });

  /// 全部游戏的关卡（备份/导出用）
  Future<List<GameLevel>> getAllLevels() => _wrap('getAllLevels', () async {
    final db = await _dbHelper.database;
    final maps = await db.query('game_levels', where: 'is_deleted = 0', orderBy: 'level_no ASC');
    return maps.map((m) => GameLevel.fromJson(m)).toList();
  });

  Future<int> insertLevel(GameLevel e) => _wrap('insertLevel', () async {
    final db = await _dbHelper.database;
    return db.transaction((txn) async {
      final parents = await txn.query(
        'games',
        columns: ['id'],
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [e.gameId],
        limit: 1,
      );
      if (parents.isEmpty) return 0;
      final result = await txn.insert('game_levels', e.toJson());
      await txn.update(
        'games',
        {'updated_at': DateTime.now().toUtc().toIso8601String()},
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [e.gameId],
      );
      return result;
    });
  });

  Future<int> updateLevel(GameLevel e) => _wrap('updateLevel', () async {
    final db = await _dbHelper.database;
    return db.transaction((txn) async {
      final parents = await txn.query(
        'games',
        columns: ['id'],
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [e.gameId],
        limit: 1,
      );
      if (parents.isEmpty) return 0;
      final result = await txn.update(
        'game_levels',
        e.toJson(),
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [e.id],
      );
      if (result > 0) {
        await txn.update(
          'games',
          {'updated_at': DateTime.now().toUtc().toIso8601String()},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [e.gameId],
        );
      }
      return result;
    });
  });

  // 子组行无独立墓碑/回收站，直接硬删，并在同一事务触碰父行。
  Future<int> deleteLevel(String id) => _wrap('deleteLevel', () async {
    final db = await _dbHelper.database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        'game_levels',
        columns: ['game_id'],
        where: 'id = ?',
        whereArgs: [id],
      );
      final result = await txn.delete('game_levels', where: 'id = ?', whereArgs: [id]);
      if (result > 0 && rows.isNotEmpty) {
        await txn.update(
          'games',
          {'updated_at': DateTime.now().toUtc().toIso8601String()},
          where: 'id = ?',
          whereArgs: [rows.first['game_id']],
        );
      }
      return result;
    });
  });

}
