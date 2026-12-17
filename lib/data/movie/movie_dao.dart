import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../../models/data_models.dart';
import '../database_helper.dart';
import '../like_util.dart';
import '../../utils/work_title_sort.dart';
import '../playlist/playlist_dao.dart';

/// 影视数据访问对象
class MovieDao {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<T> _wrap<T>(String op, Future<T> Function() fn) async {
    try {
      return await fn();
    } catch (e) {
      debugPrint('[MovieDao] $op error: $e');
      rethrow;
    }
  }

  // 获取所有影视记录（未删除的）
  Future<List<Movie>> getAllMovies({int sortMode = 0}) => _wrap('getAllMovies', () async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'movies',
      where: 'is_deleted = ?',
      whereArgs: [0],
      orderBy: _buildMovieOrderBy(sortMode),
    );
    final movies = List.generate(maps.length, (i) => Movie.fromJson(maps[i]));
    if (sortMode == 5) {
      sortWorksByTitle(movies, titleOf: (w) => w.title, idOf: (w) => w.id);
    }
    return movies;
  });

  // 根据ID获取影视记录
  Future<Movie?> getMovieById(String id) => _wrap('getMovieById', () async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'movies',
      where: 'id = ? AND is_deleted = ?',
      whereArgs: [id, 0],
    );
    if (maps.isEmpty) return null;
    return Movie.fromJson(maps.first);
  });

  // 分页查询影视记录
  Future<List<Movie>> getMoviesPaged({String? status, String? category, int limit = 20, int offset = 0, int sortMode = 0}) => _wrap('getMoviesPaged', () async {
    final db = await _dbHelper.database;
    String where = 'is_deleted = 0';
    List<dynamic> whereArgs = [];
    if (status != null && status.isNotEmpty) {
      where += ' AND status = ?';
      whereArgs.add(status);
    }
    if (category != null && category.isNotEmpty) {
      where += ' AND category = ?';
      whereArgs.add(category);
    }
    final maps = await db.query('movies', where: where, whereArgs: whereArgs,
        orderBy: _buildMovieOrderBy(sortMode),
        limit: sortMode == 5 ? null : limit,
        offset: sortMode == 5 ? null : offset);
    final movies = List.generate(maps.length, (i) => Movie.fromJson(maps[i]));
    if (sortMode != 5) return movies;
    sortWorksByTitle(movies, titleOf: (w) => w.title, idOf: (w) => w.id);
    if (offset >= movies.length) return [];
    final end = offset + limit;
    return movies.sublist(offset, end > movies.length ? movies.length : end);
  });

  static String _buildMovieOrderBy(int sortMode) {
    // 不用 NULLS LAST（SQLite 3.30+ 才支持，Android 11 及以下会报语法错误），
    // 改用 "col IS NULL, col DESC"：IS NULL 非空行为 0 升序在前，空值自然垫底
    switch (sortMode) {
      case 1: return 'created_at DESC';
      case 2: return 'rating IS NULL, rating DESC, updated_at DESC';
      case 3: return 'watch_date IS NULL, watch_date DESC, created_at DESC';
      case 4: return 'release_date IS NULL, release_date DESC, created_at DESC';
      default: return 'updated_at DESC';
    }
  }

  // 根据状态筛选影视记录
  Future<List<Movie>> getMoviesByStatus(String status) => _wrap('getMoviesByStatus', () async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'movies',
      where: 'status = ? AND is_deleted = ?',
      whereArgs: [status, 0],
      orderBy: 'created_at DESC',
    );
    return List.generate(maps.length, (i) => Movie.fromJson(maps[i]));
  });

  // 根据导演筛选
  Future<List<Movie>> getMoviesByDirector(String director) => _wrap('getMoviesByDirector', () async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'movies',
      where: 'directors LIKE ? AND is_deleted = ?',
      whereArgs: ['%$director%', 0],
      orderBy: 'created_at DESC',
    );
    return maps.map((m) => Movie.fromJson(m))
        .where((movie) => movie.directors.contains(director))
        .toList();
  });

  // 根据编剧筛选
  Future<List<Movie>> getMoviesByWriter(String writer) => _wrap('getMoviesByWriter', () async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'movies',
      where: 'writers LIKE ? AND is_deleted = ?',
      whereArgs: ['%$writer%', 0],
      orderBy: 'created_at DESC',
    );
    return maps.map((m) => Movie.fromJson(m))
        .where((movie) => movie.writers.contains(writer))
        .toList();
  });

  // 根据演员筛选
  Future<List<Movie>> getMoviesByActor(String actor) => _wrap('getMoviesByActor', () async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'movies',
      where: 'actors LIKE ? AND is_deleted = ?',
      whereArgs: ['%$actor%', 0],
      orderBy: 'created_at DESC',
    );
    return maps.map((m) => Movie.fromJson(m))
        .where((movie) => movie.actors.contains(actor))
        .toList();
  });

  // 根据类型筛选
  Future<List<Movie>> getMoviesByGenre(String genre) => _wrap('getMoviesByGenre', () async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'movies',
      where: 'genres LIKE ? AND is_deleted = ?',
      whereArgs: ['%$genre%', 0],
      orderBy: 'created_at DESC',
    );
    return maps.map((m) => Movie.fromJson(m))
        .where((movie) => movie.genres.contains(genre))
        .toList();
  });

  // 搜索影视（标题或别名）
  Future<List<Movie>> searchMovies(String keyword) => _wrap('searchMovies', () async {
    final db = await _dbHelper.database;
    final likeKeyword = likePattern(keyword);
    final List<Map<String, dynamic>> maps = await db.query(
      'movies',
      where: "(title LIKE ? ESCAPE '\\' OR alternate_titles LIKE ? ESCAPE '\\') AND is_deleted = ?",
      whereArgs: [likeKeyword, likeKeyword, 0],
      orderBy: 'created_at DESC',
    );
    return maps.map((m) => Movie.fromJson(m)).toList();
  });

  // 添加影视记录
  Future<int> insertMovie(Movie movie) => _wrap('insertMovie', () async {
    final db = await _dbHelper.database;
    return await db.insert('movies', movie.toJson());
  });

  // 更新影视记录
  Future<int> updateMovie(Movie movie) => _wrap('updateMovie', () async {
    final db = await _dbHelper.database;
    return await db.update(
      'movies',
      movie.toJson(),
      where: 'id = ? AND is_deleted = 0',
      whereArgs: [movie.id],
    );
  });

  // 仅更新封面偏移量（不触发全量刷新）
  Future<int> updateCoverOffset(String movieId, double offset) => _wrap('updateCoverOffset', () async {
    final db = await _dbHelper.database;
    return await db.update('movies', {
      'cover_offset': offset,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, where: 'id = ? AND is_deleted = 0', whereArgs: [movieId]);
  });

  // 删除影视记录（软删除）
  Future<int> deleteMovie(String id) => _wrap('deleteMovie', () async {
    final db = await _dbHelper.database;
    return await db.transaction((txn) async {
      final result = await txn.update(
        'movies',
        {'is_deleted': 1, 'updated_at': DateTime.now().toUtc().toIso8601String()},
        where: 'id = ?',
        whereArgs: [id],
      );
      // 片单保留条目引用（可恢复），仅刷新计数排除已删媒体
      await PlaylistDao.refreshItemCountsForMedia(txn, id, 'movie');
      return result;
    });
  });

  // 获取所有导演（去重）
  Future<List<String>> getAllDirectors() => _wrap('getAllDirectors', () async {
    final movies = await getAllMovies();
    final directors = <String>{};
    for (final movie in movies) {
      directors.addAll(movie.directors);
    }
    return directors.toList()..sort();
  });

  // 获取所有编剧（去重）
  Future<List<String>> getAllWriters() => _wrap('getAllWriters', () async {
    final movies = await getAllMovies();
    final writers = <String>{};
    for (final movie in movies) {
      writers.addAll(movie.writers);
    }
    return writers.toList()..sort();
  });

  // 获取所有演员（去重）
  Future<List<String>> getAllActors() => _wrap('getAllActors', () async {
    final movies = await getAllMovies();
    final actors = <String>{};
    for (final movie in movies) {
      actors.addAll(movie.actors);
    }
    return actors.toList()..sort();
  });

  // 获取所有类型（去重）
  Future<List<String>> getAllGenres() => _wrap('getAllGenres', () async {
    final movies = await getAllMovies();
    final genres = <String>{};
    for (final movie in movies) {
      genres.addAll(movie.genres);
    }
    return genres.toList()..sort();
  });

  // 一次性获取所有元数据（导演、编剧、演员、类型）
  Future<Map<String, List<String>>> getAllMetadata() => _wrap('getAllMetadata', () async {
    final movies = await getAllMovies();
    final directors = <String>{};
    final writers = <String>{};
    final actors = <String>{};
    final genres = <String>{};
    for (final movie in movies) {
      directors.addAll(movie.directors);
      writers.addAll(movie.writers);
      actors.addAll(movie.actors);
      genres.addAll(movie.genres);
    }
    return {
      'directors': directors.toList()..sort(),
      'writers': writers.toList()..sort(),
      'actors': actors.toList()..sort(),
      'genres': genres.toList()..sort(),
    };
  });

  // ========== 回收站相关方法 ==========

  // 获取已删除的影视
  Future<List<Movie>> getDeletedMovies() => _wrap('getDeletedMovies', () async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'movies',
      where: 'is_deleted = ?',
      whereArgs: [1],
      orderBy: 'created_at DESC',
    );
    return List.generate(maps.length, (i) => Movie.fromJson(maps[i]));
  });

  // 恢复已删除的影视
  Future<int> restoreMovie(String id) => _wrap('restoreMovie', () async {
    final db = await _dbHelper.database;
    return await db.transaction((txn) async {
      final result = await txn.update(
        'movies',
        {'is_deleted': 0, 'updated_at': DateTime.now().toUtc().toIso8601String()},
        where: 'id = ?',
        whereArgs: [id],
      );
      await PlaylistDao.refreshItemCountsForMedia(txn, id, 'movie');
      return result;
    });
  });

  // 彻底删除影视。txn 可传入外部事务复用（禁止在外层事务内再开事务，会死锁）
  Future<int> permanentDeleteMovie(String id, {DatabaseExecutor? txn}) =>
      _wrap('permanentDeleteMovie', () async {
    Future<int> run(DatabaseExecutor db) async {
      await db.delete('movie_reviews', where: 'movie_id = ?', whereArgs: [id]);
      await db.delete('movie_posters', where: 'movie_id = ?', whereArgs: [id]);
      await db.delete('movie_episodes', where: 'movie_id = ?', whereArgs: [id]);
      await db.delete('movie_people', where: 'movie_id = ?', whereArgs: [id]);
      await db.delete('movie_characters', where: 'movie_id = ?', whereArgs: [id]);
      await PlaylistDao.removeMediaFromPlaylists(db, id, 'movie');
      return await db.delete(
        'movies',
        where: 'id = ?',
        whereArgs: [id],
      );
    }
    if (txn != null) return run(txn);
    final db = await _dbHelper.database;
    // 事务内清理全部子记录与片单引用，防止孤儿数据
    return await db.transaction(run);
  });
}
