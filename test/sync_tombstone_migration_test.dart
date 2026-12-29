import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _TestPathProvider extends PathProviderPlatform {
  _TestPathProvider(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('v70 migration preserves WebDAV tombstone pushed state', () async {
    SharedPreferences.setMockInitialValues({});
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final tempDir =
        await Directory.systemTemp.createTemp('sync-migration-test-');
    final original = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(tempDir.path);
    final dbPath = p.join(tempDir.path, 'mooknote.db');

    try {
      final old = await databaseFactory.openDatabase(dbPath,
          options: OpenDatabaseOptions(
            version: 69,
            onCreate: (db, version) async {
              await db.execute('''
                CREATE TABLE sync_tombstones (
                  entity_id TEXT NOT NULL,
                  entity_type TEXT NOT NULL,
                  deleted_at TEXT NOT NULL,
                  client_id TEXT NOT NULL,
                  pushed INTEGER NOT NULL DEFAULT 0,
                  PRIMARY KEY (entity_id, entity_type)
                )
              ''');
            },
          ));
      await old.insert('sync_tombstones', {
        'entity_id': 'pushed-movie',
        'entity_type': 'movies',
        'deleted_at': '2026-01-01T00:00:00Z',
        'client_id': 'device',
        'pushed': 1,
      });
      await old.insert('sync_tombstones', {
        'entity_id': 'pending-book',
        'entity_type': 'books',
        'deleted_at': '2026-01-02T00:00:00Z',
        'client_id': 'device',
        'pushed': 0,
      });
      await old.close();

      final migrated = await DatabaseHelper.instance.database;
      final rows = await migrated.query('sync_tombstone_state',
          where: 'channel = ?', whereArgs: ['webdav'], orderBy: 'entity_id');
      expect(rows, hasLength(2));
      final byId = {for (final row in rows) row['entity_id']: row};
      expect(byId['pushed-movie']!['pushed'], 1);
      expect(byId['pushed-movie']!['cleared'], 0);
      expect(byId['pending-book']!['pushed'], 0);
    } finally {
      await DatabaseHelper.instance.close();
      PathProviderPlatform.instance = original;
      await tempDir.delete(recursive: true);
    }
  });
}
