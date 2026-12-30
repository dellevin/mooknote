import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../database_helper.dart';
import '../../models/data_models.dart';
import '../../services/search/search_document.dart';
import '../../services/search/search_ranking.dart';
import '../../services/search/search_tokenizer.dart';
import 'search_index_schema.dart';

class SearchIndexDao {
  // 分词规则或字段范围改变时递增，旧派生索引会自动重建。
  static const indexVersion = 1;

  static final _jobs = <Database, Future<void>>{};

  Future<void> _prepare(Database db) async {
    await db.transaction((txn) async {
      final state = await txn.query('search_index_state');
      if (state.isNotEmpty && state.single['version'] == indexVersion) return;
      await txn.delete('search_terms');
      await txn.delete('search_documents');
      for (final table in SearchIndexSchema.resources.keys) {
        await txn.execute(
            'INSERT OR REPLACE INTO search_dirty(resource, entity_id) SELECT ?, id FROM $table',
            [table]);
      }
      await txn.delete('search_index_state');
      await txn.insert('search_index_state', {'version': indexVersion});
    });
  }

  Future<void> synchronize({Set<String>? kinds}) async {
    if (kinds != null && kinds.isEmpty) return;
    await SearchTokenizer.initialize();
    final db = await DatabaseHelper.instance.database;
    final running = _jobs[db];
    if (running != null) await running;
    final job = _synchronize(db, kinds);
    _jobs[db] = job;
    try {
      await job;
    } finally {
      if (identical(_jobs[db], job)) _jobs.remove(db);
    }
  }

  Future<void> _synchronize(Database db, Set<String>? kinds) async {
    await _prepare(db);
    while (true) {
      final changed = await db.transaction((txn) async {
        final imageKeys = <String, Set<String>>{};
        final resources = kinds == null
            ? null
            : [
                for (final entry in SearchIndexSchema.resources.entries)
                  if (kinds.contains(entry.value)) entry.key,
              ];
        if (resources != null && resources.isEmpty) return false;
        final dirty = await txn.query('search_dirty',
            where: resources == null
                ? null
                : 'resource IN (${_marks(resources.length)})',
            whereArgs: resources,
            limit: 25);
        if (dirty.isEmpty) return false;
        final batch = txn.batch();
        for (final change in dirty) {
          final table = change['resource'] as String;
          final id = change['entity_id'] as String;
          final kind = SearchIndexSchema.resources[table]!;
          final key = '$kind:$id';
          batch.delete('search_terms', where: 'doc_key = ?', whereArgs: [key]);
          batch.delete('search_documents',
              where: 'doc_key = ?', whereArgs: [key]);
          final rows = await txn.query(table,
              where: 'id = ? AND is_deleted = 0', whereArgs: [id]);
          if (rows.isNotEmpty) {
            final row = rows.single;
            final doc = await _document(txn, kind, row, imageKeys);
            batch.insert('search_documents', doc.toRow());
            for (final terms in _chunks(doc.terms)) {
              batch.rawInsert(
                  'INSERT INTO search_terms(term, doc_key) VALUES ${List.filled(terms.length, '(?, ?)').join(',')}',
                  [
                    for (final term in terms) ...[term, key]
                  ]);
            }
          }
          batch.delete('search_dirty',
              where: 'resource = ? AND entity_id = ?', whereArgs: [table, id]);
        }
        await batch.commit(noResult: true);
        return true;
      });
      if (!changed) break;
      // 每批独立提交，让首页和正在输入的新查询能插入执行。
      await Future<void>.delayed(Duration.zero);
    }
  }

  // 资料读取和标签筛选不需要倒排索引，不应被首次全文建索引挡住。
  Future<List<SearchDocument>> documents(
      {Set<String>? kinds, Set<String>? keys}) async {
    if (keys != null && keys.isEmpty || kinds != null && kinds.isEmpty) {
      return [];
    }
    final db = await DatabaseHelper.instance.database;
    final docs = <SearchDocument>[];
    final imageKeys = <String, Set<String>>{};
    for (final entry in SearchIndexSchema.resources.entries) {
      final kind = entry.value;
      if (kinds != null && !kinds.contains(kind)) continue;
      final ids = keys == null
          ? null
          : {
              for (final key in keys)
                if (key.startsWith('$kind:')) key.substring(kind.length + 1),
            };
      if (ids != null && ids.isEmpty) continue;
      final chunks = ids == null ? <List<String>?>[null] : _chunks(ids);
      for (final chunk in chunks) {
        final rows = await db.query(entry.key,
            where:
                'is_deleted = 0${chunk == null ? '' : ' AND id IN (${_marks(chunk.length)})'}',
            whereArgs: chunk);
        for (final row in rows) {
          docs.add(await _document(db, kind, row, imageKeys));
        }
      }
    }
    return docs;
  }

  Future<SearchDocument> _document(DatabaseExecutor db, String kind,
      Map<String, dynamic> row, Map<String, Set<String>> imageKeys) async {
    if (kind != 'custom') return SearchDocument.fromData(kind, row);
    final moduleId = row['module_id'] as String;
    if (!imageKeys.containsKey(moduleId)) {
      final designs = await db.query('custom_module_designs',
          where: 'module_id = ? AND is_active = 1 AND is_deleted = 0',
          whereArgs: [moduleId],
          limit: 1);
      imageKeys[moduleId] = {
        if (designs.isNotEmpty)
          for (final field
              in CustomModuleDesign.fromJson(designs.single).fields)
            if (field.type == CustomFieldType.poster ||
                field.type == CustomFieldType.multiImage)
              field.key,
      };
    }
    return SearchDocument.fromData(kind, row, imageKeys: imageKeys[moduleId]!);
  }

  Future<List<SearchHit>> search(String query,
      {Set<String>? kinds,
      SearchMode mode = SearchMode.fullText,
      Iterable<String> names = const []}) async {
    if (kinds != null && kinds.isEmpty) return [];
    if (query.trim().isEmpty && mode != SearchMode.sameCharacter) {
      return MemorySearchIndex.rank(await documents(kinds: kinds), query,
          mode: mode);
    }
    await SearchTokenizer.initialize();
    final db = await DatabaseHelper.instance.database;
    await _prepare(db);
    final resources = [
      for (final e in SearchIndexSchema.resources.entries)
        if (kinds == null || kinds.contains(e.value)) e.key
    ];
    if (resources.isEmpty) return [];
    final pending = await db.query('search_dirty',
        where: 'resource IN (${_marks(resources.length)})',
        whereArgs: resources);
    final dirtyKeys = {
      for (final row in pending)
        '${SearchIndexSchema.resources[row['resource']]}:${row['entity_id']}'
    };

    final terms = mode == SearchMode.sameCharacter
        ? {
            for (final name in [query, ...names])
              '=${SearchTokenizer.normalize(name)}'
          }
        : SearchTokenizer.terms(query);
    final docs = <String, SearchDocument>{};
    for (final chunk in _chunks(terms)) {
      final rows = await db.rawQuery(
          'SELECT d.* FROM search_documents d WHERE d.doc_key IN '
          '(SELECT doc_key FROM search_terms WHERE term IN (${_marks(chunk.length)})) '
          "${kinds == null ? '' : 'AND d.kind IN (${_marks(kinds.length)})'}",
          [...chunk, ...?kinds]);
      for (final row in rows) {
        final doc = SearchDocument.fromRow(row);
        if (!dirtyKeys.contains(doc.key)) docs[doc.key] = doc;
      }
    }
    for (final doc in await documents(kinds: kinds, keys: dirtyKeys)) {
      docs[doc.key] = doc;
    }
    final hits = await compute(_rank, (
      docs: docs.values.toList(),
      query: query,
      mode: mode,
      names: names.toList(),
      words: SearchTokenizer.words(query).toSet(),
    ));
    if (pending.isNotEmpty && !_jobs.containsKey(db)) {
      unawaited(synchronize(kinds: kinds)
          .catchError((Object error, StackTrace stack) {
        debugPrint('[SearchIndex] 后台索引更新失败: ${error.runtimeType}');
      }));
    }
    return hits;
  }

  static List<SearchHit> _rank(
          ({
            List<SearchDocument> docs,
            String query,
            SearchMode mode,
            List<String> names,
            Set<String> words
          }) request) =>
      MemorySearchIndex.rank(request.docs, request.query,
          mode: request.mode, names: request.names, queryWords: request.words);

  static String _marks(int count) => List.filled(count, '?').join(',');
  static List<List<String>> _chunks(Iterable<String> values) {
    final list = values.toList();
    return [
      for (var i = 0; i < list.length; i += 400)
        list.sublist(i, (i + 400).clamp(0, list.length))
    ];
  }
}
