import 'package:sqflite/sqflite.dart';

/// 派生索引只存于原数据库；触发器覆盖 DAO、导入、增量同步的直接 SQL 写入。
class SearchIndexSchema {
  static const resources = <String, String>{
    'movies': 'movie',
    'books': 'book',
    'games': 'game',
    'notes': 'note',
    'movie_characters': 'movieCharacter',
    'book_characters': 'bookCharacter',
    'game_characters': 'gameCharacter',
    'movie_episodes': 'episode',
    'book_chapters': 'chapter',
    'game_levels': 'level',
    'custom_module_items': 'custom',
  };

  static Future<void> create(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS search_documents (
      doc_key TEXT PRIMARY KEY, kind TEXT NOT NULL, entity_id TEXT NOT NULL,
      parent_kind TEXT, parent_id TEXT, fields_json TEXT NOT NULL,
      data_json TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE IF NOT EXISTS search_terms (
      term TEXT NOT NULL, doc_key TEXT NOT NULL,
      PRIMARY KEY(term, doc_key))''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_search_terms_doc ON search_terms(doc_key)');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_search_documents_kind ON search_documents(kind, entity_id)');
    await db.execute('''CREATE TABLE IF NOT EXISTS search_dirty (
      resource TEXT NOT NULL, entity_id TEXT NOT NULL,
      PRIMARY KEY(resource, entity_id))''');
    await db.execute(
        'CREATE TABLE IF NOT EXISTS search_index_state (version INTEGER NOT NULL)');
    for (final table in resources.keys) {
      for (final (operation, row) in [
        ('INSERT', 'NEW'),
        ('UPDATE', 'NEW'),
        ('DELETE', 'OLD')
      ]) {
        await db.execute(
            '''CREATE TRIGGER IF NOT EXISTS search_${table}_${operation.toLowerCase()}
          AFTER $operation ON $table BEGIN
          INSERT OR REPLACE INTO search_dirty(resource, entity_id) VALUES('$table', $row.id);
          ${operation == 'UPDATE' ? "INSERT OR REPLACE INTO search_dirty(resource, entity_id) VALUES('$table', OLD.id);" : ''}
          END''');
      }
    }
    // 更改表单设计后，图片字段和文本字段的可检索范围也随之更新。
    for (final (operation, row) in [
      ('INSERT', 'NEW'),
      ('UPDATE', 'NEW'),
      ('DELETE', 'OLD')
    ]) {
      await db.execute(
          '''CREATE TRIGGER IF NOT EXISTS search_design_${operation.toLowerCase()}
        AFTER $operation ON custom_module_designs BEGIN
        INSERT OR REPLACE INTO search_dirty(resource, entity_id)
          SELECT 'custom_module_items', id FROM custom_module_items WHERE module_id = $row.module_id;
        END''');
    }
  }
}
