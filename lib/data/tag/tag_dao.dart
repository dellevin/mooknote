import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../database_helper.dart';
import '../../services/sync/incremental/sync_tombstones.dart';

class TagDao {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<T> _wrap<T>(String op, Future<T> Function() fn) async {
    try {
      return await fn();
    } catch (e) {
      debugPrint('[TagDao] $op error: $e');
      rethrow;
    }
  }

  /// 获取指定类型的所有标签，按同级排序值 + 名称排序
  /// [excludeHidden] 为 true 时，过滤掉隐藏标签
  Future<List<Map<String, dynamic>>> getTagsByType(String type, {bool excludeHidden = false}) => _wrap('getTagsByType', () async {
    final db = await _dbHelper.database;
    final where = excludeHidden ? 'type = ? AND is_hidden = 0' : 'type = ?';
    return await db.query('tags',
        where: where,
        whereArgs: [type],
        orderBy: 'sort_order ASC, name ASC');
  });

  /// 根据ID获取标签
  Future<Map<String, dynamic>?> getTagById(String id) => _wrap('getTagById', () async {
    final db = await _dbHelper.database;
    final results = await db.query('tags', where: 'id = ?', whereArgs: [id]);
    return results.isNotEmpty ? results.first : null;
  });

  /// 添加标签，返回新标签ID。可选指定父级分类ID（空串为顶级）
  Future<String> addTag(String name, String type, {String parentId = ''}) => _wrap('addTag', () async {
    final db = await _dbHelper.database;
    final id = 'tag_${const Uuid().v4()}';
    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('tags', {
      'id': id,
      'name': name,
      'type': type,
      'parent_id': parentId,
      'created_at': now,
      'updated_at': now,
    });
    return id;
  });

  /// 设置标签的父级分类ID（空串表示顶级）。校验父级不能是自身或自己的后代，防止成环
  Future<bool> setTagParent(String tagId, String parentId) => _wrap('setTagParent', () async {
    final db = await _dbHelper.database;
    final tag = await getTagById(tagId);
    if (tag == null) return false;

    if (parentId.isNotEmpty) {
      if (parentId == tagId) return false;
      final type = tag['type'] as String;
      // 父标签必须存在且类型一致，否则子标签会从层级浏览中消失
      final parent = await getTagById(parentId);
      if (parent == null || parent['type'] != type) return false;
      final descendants = await _collectDescendantIds(db, tagId, type);
      if (descendants.contains(parentId)) return false;
    }

    await db.update('tags', {
      'parent_id': parentId,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, where: 'id = ?', whereArgs: [tagId]);
    return true;
  });

  /// 重排某父级下的子标签顺序：[orderedIds] 为排好序的完整同级 ID 列表，
  /// [movedTagId] 为被拖拽的标签（若原属其它父级会先改其 parent_id，含环校验）
  Future<bool> reorderSiblings(String type, String parentId, List<String> orderedIds, String movedTagId) => _wrap('reorderSiblings', () async {
    final db = await _dbHelper.database;
    if (parentId.isNotEmpty) {
      if (parentId == movedTagId) return false;
      final parent = await getTagById(parentId);
      if (parent == null || parent['type'] != type) return false;
      final descendants = await _collectDescendantIds(db, movedTagId, type);
      if (descendants.contains(parentId)) return false;
    }

    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      await txn.update('tags', {'parent_id': parentId, 'updated_at': now},
          where: 'id = ?', whereArgs: [movedTagId]);
      for (var i = 0; i < orderedIds.length; i++) {
        await txn.update('tags', {'sort_order': i, 'updated_at': now},
            where: 'id = ? AND type = ?', whereArgs: [orderedIds[i], type]);
      }
    });
    return true;
  });

  /// 收集某标签的所有后代ID集合（BFS，用于环校验）
  Future<Set<String>> _collectDescendantIds(Database db, String tagId, String type) async {
    final result = <String>{};
    final queue = <String>[tagId];
    while (queue.isNotEmpty) {
      final parent = queue.removeAt(0);
      final children = await db.query('tags',
          where: 'type = ? AND parent_id = ?', whereArgs: [type, parent]);
      for (final child in children) {
        final id = child['id'] as String;
        if (result.add(id)) {
          queue.add(id);
        }
      }
    }
    return result;
  }

  /// 重命名标签，同时级联更新所有关联条目（事务保护）
  Future<bool> renameTag(String tagId, String newName) => _wrap('renameTag', () async {
    final db = await _dbHelper.database;

    final tag = await getTagById(tagId);
    if (tag == null) return false;

    final oldName = tag['name'] as String;
    final type = tag['type'] as String;
    if (oldName == newName) return true;

    // 检查新名称是否已存在同类型标签
    final existing = await db.query('tags',
        where: 'name = ? AND type = ? AND id != ?',
        whereArgs: [newName, type, tagId]);
    if (existing.isNotEmpty) return false;

    await db.transaction((txn) async {
      await txn.update('tags', {
        'name': newName,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, where: 'id = ?', whereArgs: [tagId]);

      switch (type) {
        case 'movie_genre':
          await _cascadeRenameInMovies(txn, oldName, newName);
        case 'book_genre':
          await _cascadeRenameInBooks(txn, oldName, newName);
        case 'note_tag':
          await _cascadeRenameInNotes(txn, oldName, newName);
        case 'game_genre':
          await _cascadeRenameInGames(txn, oldName, newName);
      }
    });

    return true;
  });

  /// 删除标签（事务保护）
  /// [replacementName] 不为 null 时，先将所有条目中的旧标签替换为新标签，再删除
  /// [replacementName] 为 null 时，从所有条目中移除该标签
  Future<void> deleteTag(String tagId, {String? replacementName}) => _wrap('deleteTag', () async {
    final db = await _dbHelper.database;

    final tag = await getTagById(tagId);
    if (tag == null) return;

    final name = tag['name'] as String;
    final type = tag['type'] as String;

    await db.transaction((txn) async {
      if (replacementName != null && replacementName != name) {
        await _ensureTagExists(txn, replacementName, type);
        switch (type) {
          case 'movie_genre':
            await _cascadeRenameInMovies(txn, name, replacementName);
          case 'book_genre':
            await _cascadeRenameInBooks(txn, name, replacementName);
          case 'note_tag':
            await _cascadeRenameInNotes(txn, name, replacementName);
          case 'game_genre':
            await _cascadeRenameInGames(txn, name, replacementName);
        }
      } else if (replacementName == null) {
        switch (type) {
          case 'movie_genre':
            await _cascadeDeleteFromMovies(txn, name);
          case 'book_genre':
            await _cascadeDeleteFromBooks(txn, name);
          case 'note_tag':
            await _cascadeDeleteFromNotes(txn, name);
          case 'game_genre':
            await _cascadeDeleteFromGames(txn, name);
        }
      }

      await txn.update('tags', {
        'parent_id': '',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, where: 'parent_id = ?', whereArgs: [tagId]);
      await txn.delete('tags', where: 'id = ?', whereArgs: [tagId]);
      // LAN 全量快照合并靠墓碑阻止被对端旧快照复活
      await SyncTombstones.record('tags', tagId, txn);
    });
  });

  /// 仅删除标签本身，不级联影响已有条目（标签名保留在条目上）
  Future<void> deleteTagOnly(String tagId) => _wrap('deleteTagOnly', () async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await txn.update('tags', {
        'parent_id': '',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, where: 'parent_id = ?', whereArgs: [tagId]);
      await txn.delete('tags', where: 'id = ?', whereArgs: [tagId]);
      await SyncTombstones.record('tags', tagId, txn);
    });
  });

  /// 切换标签的隐藏状态
  Future<void> toggleHidden(String tagId) => _wrap('toggleHidden', () async {
    final db = await _dbHelper.database;
    await db.rawUpdate(
      'UPDATE tags SET is_hidden = 1 - is_hidden, updated_at = ? WHERE id = ?',
      [DateTime.now().toUtc().toIso8601String(), tagId],
    );
  });

  /// 确保标签存在（用于替换操作）
  Future<void> _ensureTagExists(Transaction txn, String name, String type) async {
    final existing = await txn.query('tags',
        where: 'name = ? AND type = ?', whereArgs: [name, type]);
    if (existing.isEmpty) {
      final id = 'tag_${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(1 << 20)}';
      final now = DateTime.now().toUtc().toIso8601String();
      await txn.insert('tags', {
        'id': id,
        'name': name,
        'type': type,
        'created_at': now,
        'updated_at': now,
      });
    }
  }

  // ====== 级联重命名 ======

  Future<void> _cascadeRenameInMovies(Transaction txn, String oldName, String newName) async {
    final movies = await txn.query('movies',
        where: "is_deleted = 0 AND genres LIKE ?", whereArgs: ['%$oldName%']);
    final now = DateTime.now().toUtc().toIso8601String();
    for (final row in movies) {
      final genres = _parseList(row['genres']);
      if (!genres.contains(oldName)) continue;
      final updated = _replaceDedup(genres, oldName, newName);
      await txn.update('movies', {
        'genres': jsonEncode(updated),
        'updated_at': now,
      }, where: 'id = ?', whereArgs: [row['id']]);
    }
  }

  Future<void> _cascadeRenameInBooks(Transaction txn, String oldName, String newName) async {
    final books = await txn.query('books',
        where: "is_deleted = 0 AND genres LIKE ?", whereArgs: ['%$oldName%']);
    final now = DateTime.now().toUtc().toIso8601String();
    for (final row in books) {
      final genres = _parseList(row['genres']);
      if (!genres.contains(oldName)) continue;
      final updated = _replaceDedup(genres, oldName, newName);
      await txn.update('books', {
        'genres': jsonEncode(updated),
        'updated_at': now,
      }, where: 'id = ?', whereArgs: [row['id']]);
    }
  }

  Future<void> _cascadeRenameInNotes(Transaction txn, String oldName, String newName) async {
    final notes = await txn.query('notes',
        where: "is_deleted = 0 AND tags LIKE ?", whereArgs: ['%$oldName%']);
    final now = DateTime.now().toUtc().toIso8601String();
    for (final row in notes) {
      final tags = _parseList(row['tags']);
      if (!tags.contains(oldName)) continue;
      final updated = _replaceDedup(tags, oldName, newName);
      await txn.update('notes', {
        'tags': jsonEncode(updated),
        'updated_at': now,
      }, where: 'id = ?', whereArgs: [row['id']]);
    }
  }

  Future<void> _cascadeRenameInGames(Transaction txn, String oldName, String newName) async {
    final games = await txn.query('games',
        where: "is_deleted = 0 AND genres LIKE ?", whereArgs: ['%$oldName%']);
    final now = DateTime.now().toUtc().toIso8601String();
    for (final row in games) {
      final genres = _parseList(row['genres']);
      if (!genres.contains(oldName)) continue;
      final updated = _replaceDedup(genres, oldName, newName);
      await txn.update('games', {
        'genres': jsonEncode(updated),
        'updated_at': now,
      }, where: 'id = ?', whereArgs: [row['id']]);
    }
  }

  /// 替换列表元素并去除因替换产生的重复项（如 ["A","B"] 中 A→B 得到 ["B"]）
  List<String> _replaceDedup(List<String> list, String oldName, String newName) {
    final result = <String>[];
    for (final item in list) {
      final v = item == oldName ? newName : item;
      if (!result.contains(v)) result.add(v);
    }
    return result;
  }

  // ====== 级联删除 ======

  Future<void> _cascadeDeleteFromMovies(Transaction txn, String tagName) async {
    final movies = await txn.query('movies',
        where: "is_deleted = 0 AND genres LIKE ?", whereArgs: ['%$tagName%']);
    final now = DateTime.now().toUtc().toIso8601String();
    for (final row in movies) {
      final genres = _parseList(row['genres']);
      if (!genres.contains(tagName)) continue;
      genres.removeWhere((g) => g == tagName);
      await txn.update('movies', {
        'genres': jsonEncode(genres),
        'updated_at': now,
      }, where: 'id = ?', whereArgs: [row['id']]);
    }
  }

  Future<void> _cascadeDeleteFromBooks(Transaction txn, String tagName) async {
    final books = await txn.query('books',
        where: "is_deleted = 0 AND genres LIKE ?", whereArgs: ['%$tagName%']);
    final now = DateTime.now().toUtc().toIso8601String();
    for (final row in books) {
      final genres = _parseList(row['genres']);
      if (!genres.contains(tagName)) continue;
      genres.removeWhere((g) => g == tagName);
      await txn.update('books', {
        'genres': jsonEncode(genres),
        'updated_at': now,
      }, where: 'id = ?', whereArgs: [row['id']]);
    }
  }

  Future<void> _cascadeDeleteFromNotes(Transaction txn, String tagName) async {
    final notes = await txn.query('notes',
        where: "is_deleted = 0 AND tags LIKE ?", whereArgs: ['%$tagName%']);
    final now = DateTime.now().toUtc().toIso8601String();
    for (final row in notes) {
      final tags = _parseList(row['tags']);
      if (!tags.contains(tagName)) continue;
      tags.removeWhere((t) => t == tagName);
      await txn.update('notes', {
        'tags': jsonEncode(tags),
        'updated_at': now,
      }, where: 'id = ?', whereArgs: [row['id']]);
    }
  }

  Future<void> _cascadeDeleteFromGames(Transaction txn, String tagName) async {
    final games = await txn.query('games',
        where: "is_deleted = 0 AND genres LIKE ?", whereArgs: ['%$tagName%']);
    final now = DateTime.now().toUtc().toIso8601String();
    for (final row in games) {
      final genres = _parseList(row['genres']);
      if (!genres.contains(tagName)) continue;
      genres.removeWhere((g) => g == tagName);
      await txn.update('games', {
        'genres': jsonEncode(genres),
        'updated_at': now,
      }, where: 'id = ?', whereArgs: [row['id']]);
    }
  }

  /// 解析 JSON 字符串列表
  List<String> _parseList(dynamic data) {
    if (data == null) return [];
    if (data is List) return data.map((e) => e.toString()).toList();
    if (data is String) {
      if (data.isEmpty || data == '[]') return [];
      try {
        final decoded = jsonDecode(data);
        if (decoded is List) {
          return decoded.map((e) => e.toString()).toList();
        }
      } catch (_) {
        return data.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      }
    }
    return [];
  }
}
