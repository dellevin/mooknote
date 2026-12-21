import 'package:flutter/foundation.dart';
import '../database_helper.dart';
import '../../models/data_models.dart';
import '../../models/progress_summary.dart';

/// 影视分集记录数据访问对象
class MovieEpisodeDao {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<T> _wrap<T>(String op, Future<T> Function() fn) async {
    try {
      return await fn();
    } catch (e) {
      debugPrint('[MovieEpisodeDao] $op error: $e');
      rethrow;
    }
  }

  /// 获取某影片的全部分集（按集号升序）
  Future<List<MovieEpisode>> getEpisodesByMovieId(String movieId) => _wrap('getEpisodesByMovieId', () async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'movie_episodes',
      where: 'movie_id = ? AND is_deleted = 0',
      whereArgs: [movieId],
      orderBy: 'episode_no ASC',
    );
    return maps.map((m) => MovieEpisode.fromJson(m)).toList();
  });

  /// 批量汇总多部影视的分集完成进度。
  Future<Map<String, ProgressSummary>> getProgressSummaries(
      Iterable<String> movieIds) async {
    final ids = movieIds.toSet().toList();
    if (ids.isEmpty) return {};
    return _wrap('getProgressSummaries', () async {
      final db = await _dbHelper.database;
      final placeholders = List.filled(ids.length, '?').join(',');
      final rows = await db.rawQuery('''
        SELECT movie_id, COUNT(*) AS total,
          SUM(CASE WHEN watched = 1 THEN 1 ELSE 0 END) AS done
        FROM movie_episodes
        WHERE is_deleted = 0 AND movie_id IN ($placeholders)
        GROUP BY movie_id
      ''', ids);
      return {
        for (final row in rows)
          row['movie_id'] as String: ProgressSummary(
            done: (row['done'] as num?)?.toInt() ?? 0,
            total: (row['total'] as num).toInt(),
          ),
      };
    });
  }

  Future<MovieEpisode?> getEpisodeById(String id) => _wrap('getEpisodeById', () async {
    final db = await _dbHelper.database;
    final maps = await db.query('movie_episodes', where: 'id = ? AND is_deleted = 0', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return MovieEpisode.fromJson(maps.first);
  });

  /// 全部影片的分集（备份/导出用）
  Future<List<MovieEpisode>> getAllEpisodes() => _wrap('getAllEpisodes', () async {
    final db = await _dbHelper.database;
    final maps = await db.query('movie_episodes', where: 'is_deleted = 0', orderBy: 'episode_no ASC');
    return maps.map((m) => MovieEpisode.fromJson(m)).toList();
  });

  Future<int> insertEpisode(MovieEpisode e) => _wrap('insertEpisode', () async {
    final db = await _dbHelper.database;
    return db.transaction((txn) async {
      final parents = await txn.query(
        'movies',
        columns: ['id'],
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [e.movieId],
        limit: 1,
      );
      if (parents.isEmpty) return 0;
      final result = await txn.insert('movie_episodes', e.toJson());
      await txn.update(
        'movies',
        {'updated_at': DateTime.now().toUtc().toIso8601String()},
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [e.movieId],
      );
      return result;
    });
  });

  Future<int> updateEpisode(MovieEpisode e) => _wrap('updateEpisode', () async {
    final db = await _dbHelper.database;
    return db.transaction((txn) async {
      final parents = await txn.query(
        'movies',
        columns: ['id'],
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [e.movieId],
        limit: 1,
      );
      if (parents.isEmpty) return 0;
      final result = await txn.update(
        'movie_episodes',
        e.toJson(),
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [e.id],
      );
      if (result > 0) {
        await txn.update(
          'movies',
          {'updated_at': DateTime.now().toUtc().toIso8601String()},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [e.movieId],
        );
      }
      return result;
    });
  });

  // 子组行无独立墓碑/回收站，直接硬删，并在同一事务触碰父行。
  Future<int> deleteEpisode(String id) => _wrap('deleteEpisode', () async {
    final db = await _dbHelper.database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        'movie_episodes',
        columns: ['movie_id'],
        where: 'id = ?',
        whereArgs: [id],
      );
      final result = await txn.delete('movie_episodes', where: 'id = ?', whereArgs: [id]);
      if (result > 0 && rows.isNotEmpty) {
        await txn.update(
          'movies',
          {'updated_at': DateTime.now().toUtc().toIso8601String()},
          where: 'id = ?',
          whereArgs: [rows.first['movie_id']],
        );
      }
      return result;
    });
  });

}
