import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../../models/data_models.dart';
import '../database_helper.dart';
import '../like_util.dart';
import '../../utils/work_title_sort.dart';
import '../playlist/playlist_dao.dart';

/// 书籍数据访问对象
class BookDao {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<T> _wrap<T>(String op, Future<T> Function() fn) async {
    try {
      return await fn();
    } catch (e) {
      debugPrint('[BookDao] $op error: $e');
      rethrow;
    }
  }

  // 获取所有未删除的书籍记录
  Future<List<Book>> getAllBooks({int sortMode = 0}) => _wrap('getAllBooks', () async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'books',
      where: 'is_deleted = ?',
      whereArgs: [0],
      orderBy: _buildBookOrderBy(sortMode),
    );
    final books = List.generate(maps.length, (i) => Book.fromJson(maps[i]));
    if (sortMode == 6) {
      sortWorksByTitle(books, titleOf: (w) => w.title, idOf: (w) => w.id);
    }
    return books;
  });

  // 分页查询书籍记录
  Future<List<Book>> getBooksPaged({String? status, String? category, int limit = 20, int offset = 0, int sortMode = 0}) => _wrap('getBooksPaged', () async {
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
    final maps = await db.query('books', where: where, whereArgs: whereArgs,
        orderBy: _buildBookOrderBy(sortMode),
        limit: sortMode == 6 ? null : limit,
        offset: sortMode == 6 ? null : offset);
    final books = List.generate(maps.length, (i) => Book.fromJson(maps[i]));
    if (sortMode != 6) return books;
    sortWorksByTitle(books, titleOf: (w) => w.title, idOf: (w) => w.id);
    if (offset >= books.length) return [];
    final end = offset + limit;
    return books.sublist(offset, end > books.length ? books.length : end);
  });

  static String _buildBookOrderBy(int sortMode) {
    // 不用 NULLS LAST（SQLite 3.30+ 才支持），改用 "col IS NULL, col DESC" 兼容写法
    switch (sortMode) {
      case 1: return 'created_at DESC';
      case 2: return 'rating IS NULL, rating DESC, updated_at DESC';
      case 3: return 'start_date IS NULL, start_date DESC, created_at DESC';
      case 4: return 'publish_date IS NULL, publish_date DESC, created_at DESC';
      case 5: return 'finish_date IS NULL, finish_date DESC, created_at DESC';
      default: return 'updated_at DESC';
    }
  }

  // 根据状态筛选书籍记录
  Future<List<Book>> getBooksByStatus(String status) => _wrap('getBooksByStatus', () async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'books',
      where: 'status = ? AND is_deleted = ?',
      whereArgs: [status, 0],
      orderBy: 'created_at DESC',
    );
    return List.generate(maps.length, (i) => Book.fromJson(maps[i]));
  });

  // 根据ID获取书籍
  Future<Book?> getBookById(String id) => _wrap('getBookById', () async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'books',
      where: 'id = ? AND is_deleted = ?',
      whereArgs: [id, 0],
    );
    if (maps.isEmpty) return null;
    return Book.fromJson(maps.first);
  });

  // 添加书籍记录
  Future<int> insertBook(Book book) => _wrap('insertBook', () async {
    final db = await _dbHelper.database;
    return await db.insert('books', book.toJson());
  });

  // 更新书籍记录
  Future<int> updateBook(Book book) => _wrap('updateBook', () async {
    final db = await _dbHelper.database;
    return await db.update(
      'books',
      book.toJson(),
      where: 'id = ? AND is_deleted = 0',
      whereArgs: [book.id],
    );
  });

  // 仅更新封面偏移量（不触发全量刷新）
  Future<int> updateCoverOffset(String bookId, double offset) => _wrap('updateCoverOffset', () async {
    final db = await _dbHelper.database;
    return await db.update('books', {
      'cover_offset': offset,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, where: 'id = ? AND is_deleted = 0', whereArgs: [bookId]);
  });

  // 软删除书籍记录（移入回收站）
  Future<int> deleteBook(String id) => _wrap('deleteBook', () async {
    final db = await _dbHelper.database;
    return await db.transaction((txn) async {
      final result = await txn.update(
        'books',
        {
          'is_deleted': 1,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      // 片单保留条目引用（可恢复），仅刷新计数排除已删媒体
      await PlaylistDao.refreshItemCountsForMedia(txn, id, 'book');
      return result;
    });
  });

  // 搜索书籍（标题、别名）
  Future<List<Book>> searchBooks(String query) => _wrap('searchBooks', () async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'books',
      where: "(title LIKE ? ESCAPE '\\' OR alternate_titles LIKE ? ESCAPE '\\') AND is_deleted = ?",
      whereArgs: [likePattern(query), likePattern(query), 0],
      orderBy: 'created_at DESC',
    );
    return List.generate(maps.length, (i) => Book.fromJson(maps[i]));
  });

  // 根据作者筛选
  Future<List<Book>> getBooksByAuthor(String author) => _wrap('getBooksByAuthor', () async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'books',
      where: "authors LIKE ? ESCAPE '\\' AND is_deleted = ?",
      whereArgs: [likePattern(author), 0],
      orderBy: 'created_at DESC',
    );
    return List.generate(maps.length, (i) => Book.fromJson(maps[i]));
  });

  // 根据类型筛选
  Future<List<Book>> getBooksByGenre(String genre) => _wrap('getBooksByGenre', () async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'books',
      where: "genres LIKE ? ESCAPE '\\' AND is_deleted = ?",
      whereArgs: [likePattern(genre), 0],
      orderBy: 'created_at DESC',
    );
    return List.generate(maps.length, (i) => Book.fromJson(maps[i]));
  });

  // ========== 回收站相关方法 ==========

  // 获取已删除的书籍
  Future<List<Book>> getDeletedBooks() => _wrap('getDeletedBooks', () async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'books',
      where: 'is_deleted = ?',
      whereArgs: [1],
      orderBy: 'created_at DESC',
    );
    return List.generate(maps.length, (i) => Book.fromJson(maps[i]));
  });

  // 恢复已删除的书籍
  Future<int> restoreBook(String id) => _wrap('restoreBook', () async {
    final db = await _dbHelper.database;
    return await db.transaction((txn) async {
      final result = await txn.update(
        'books',
        {'is_deleted': 0, 'updated_at': DateTime.now().toUtc().toIso8601String()},
        where: 'id = ?',
        whereArgs: [id],
      );
      await PlaylistDao.refreshItemCountsForMedia(txn, id, 'book');
      return result;
    });
  });

  // 彻底删除书籍。txn 可传入外部事务复用（禁止在外层事务内再开事务，会死锁）
  Future<int> permanentDeleteBook(String id, {DatabaseExecutor? txn}) =>
      _wrap('permanentDeleteBook', () async {
    Future<int> run(DatabaseExecutor db) async {
      await db.delete('book_reviews', where: 'book_id = ?', whereArgs: [id]);
      await db.delete('book_excerpts', where: 'book_id = ?', whereArgs: [id]);
      await db.delete('book_chapters', where: 'book_id = ?', whereArgs: [id]);
      await db.delete('book_people', where: 'book_id = ?', whereArgs: [id]);
      await db.delete('book_characters', where: 'book_id = ?', whereArgs: [id]);
      await PlaylistDao.removeMediaFromPlaylists(db, id, 'book');
      return await db.delete(
        'books',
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
