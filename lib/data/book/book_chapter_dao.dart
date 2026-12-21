import 'package:flutter/foundation.dart';
import '../database_helper.dart';
import '../../models/data_models.dart';
import '../../models/progress_summary.dart';

/// 书籍分章记录数据访问对象
class BookChapterDao {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<T> _wrap<T>(String op, Future<T> Function() fn) async {
    try {
      return await fn();
    } catch (e) {
      debugPrint('[BookChapterDao] $op error: $e');
      rethrow;
    }
  }

  /// 获取某书籍的全部章节（按章号升序）
  Future<List<BookChapter>> getChaptersByBookId(String bookId) => _wrap('getChaptersByBookId', () async {
    final db = await _dbHelper.database;
    final maps = await db.query(
      'book_chapters',
      where: 'book_id = ? AND is_deleted = 0',
      whereArgs: [bookId],
      orderBy: 'chapter_no ASC',
    );
    return maps.map((m) => BookChapter.fromJson(m)).toList();
  });

  /// 批量汇总多本书的章节完成进度。
  Future<Map<String, ProgressSummary>> getProgressSummaries(
      Iterable<String> bookIds) async {
    final ids = bookIds.toSet().toList();
    if (ids.isEmpty) return {};
    return _wrap('getProgressSummaries', () async {
      final db = await _dbHelper.database;
      final placeholders = List.filled(ids.length, '?').join(',');
      final rows = await db.rawQuery('''
        SELECT book_id, COUNT(*) AS total,
          SUM(CASE WHEN read = 1 THEN 1 ELSE 0 END) AS done
        FROM book_chapters
        WHERE is_deleted = 0 AND book_id IN ($placeholders)
        GROUP BY book_id
      ''', ids);
      return {
        for (final row in rows)
          row['book_id'] as String: ProgressSummary(
            done: (row['done'] as num?)?.toInt() ?? 0,
            total: (row['total'] as num).toInt(),
          ),
      };
    });
  }

  Future<BookChapter?> getChapterById(String id) => _wrap('getChapterById', () async {
    final db = await _dbHelper.database;
    final maps = await db.query('book_chapters', where: 'id = ? AND is_deleted = 0', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return BookChapter.fromJson(maps.first);
  });

  /// 全部书籍的章节（备份/导出用）
  Future<List<BookChapter>> getAllChapters() => _wrap('getAllChapters', () async {
    final db = await _dbHelper.database;
    final maps = await db.query('book_chapters', where: 'is_deleted = 0', orderBy: 'chapter_no ASC');
    return maps.map((m) => BookChapter.fromJson(m)).toList();
  });

  Future<int> insertChapter(BookChapter c) => _wrap('insertChapter', () async {
    final db = await _dbHelper.database;
    return db.transaction((txn) async {
      final parents = await txn.query(
        'books',
        columns: ['id'],
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [c.bookId],
        limit: 1,
      );
      if (parents.isEmpty) return 0;
      final result = await txn.insert('book_chapters', c.toJson());
      await txn.update(
        'books',
        {'updated_at': DateTime.now().toUtc().toIso8601String()},
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [c.bookId],
      );
      return result;
    });
  });

  Future<int> updateChapter(BookChapter c) => _wrap('updateChapter', () async {
    final db = await _dbHelper.database;
    return db.transaction((txn) async {
      final parents = await txn.query(
        'books',
        columns: ['id'],
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [c.bookId],
        limit: 1,
      );
      if (parents.isEmpty) return 0;
      final result = await txn.update(
        'book_chapters',
        c.toJson(),
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [c.id],
      );
      if (result > 0) {
        await txn.update(
          'books',
          {'updated_at': DateTime.now().toUtc().toIso8601String()},
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [c.bookId],
        );
      }
      return result;
    });
  });

  // 子组行无独立墓碑/回收站，直接硬删，并在同一事务触碰父行。
  Future<int> deleteChapter(String id) => _wrap('deleteChapter', () async {
    final db = await _dbHelper.database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        'book_chapters',
        columns: ['book_id'],
        where: 'id = ?',
        whereArgs: [id],
      );
      final result = await txn.delete('book_chapters', where: 'id = ?', whereArgs: [id]);
      if (result > 0 && rows.isNotEmpty) {
        await txn.update(
          'books',
          {'updated_at': DateTime.now().toUtc().toIso8601String()},
          where: 'id = ?',
          whereArgs: [rows.first['book_id']],
        );
      }
      return result;
    });
  });

}
