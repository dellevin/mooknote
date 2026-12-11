import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/utils/user_prefs.dart';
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

  late Directory tempDir;
  late String databasePath;
  late PathProviderPlatform originalPathProvider;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('excerpt-time-test-');
    databasePath = p.join(tempDir.path, 'mooknote.db');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(tempDir.path);
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPathProvider;
    await tempDir.delete(recursive: true);
  });

  test('new databases store a separate excerpt time', () async {
    await DatabaseHelper.instance.close();
    final file = File(databasePath);
    if (await file.exists()) await file.delete();

    final db = await DatabaseHelper.instance.database;
    final columns = await db.rawQuery('PRAGMA table_info(book_excerpts)');

    expect(columns.map((column) => column['name']), contains('excerpt_at'));
  });

  test('v64 migration backfills excerpt time from creation time', () async {
    await DatabaseHelper.instance.close();
    final file = File(databasePath);
    if (await file.exists()) await file.delete();
    const createdAt = '2026-01-02T03:04:00.000Z';
    final oldDb = await databaseFactoryFfi.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: 64,
        onCreate: (database, _) async {
          await database.execute('''
            CREATE TABLE book_excerpts (
              id TEXT PRIMARY KEY,
              book_id TEXT NOT NULL,
              chapter TEXT,
              content TEXT NOT NULL,
              comment TEXT,
              is_deleted INTEGER DEFAULT 0,
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL
            )
          ''');
          await database.insert('book_excerpts', {
            'id': 'old-excerpt',
            'book_id': 'book-1',
            'content': 'Old excerpt',
            'created_at': createdAt,
            'updated_at': createdAt,
          });
        },
      ),
    );
    await oldDb.close();

    final db = await DatabaseHelper.instance.database;
    final row = (await db.query('book_excerpts')).single;
    final excerpt = BookExcerpt.fromJson(row);

    expect(await db.getVersion(), DatabaseHelper.databaseVersion);
    expect(row['excerpt_at'], createdAt);
    expect(excerpt.excerptAt, excerpt.createdAt);
  });

  test('excerpt, creation, and update times serialize independently', () {
    final excerpt = BookExcerpt(
      id: 'excerpt-1',
      bookId: 'book-1',
      content: 'Text',
      excerptAt: DateTime.utc(2025, 1, 2, 3, 4),
      createdAt: DateTime.utc(2026, 2, 3, 4, 5),
      updatedAt: DateTime.utc(2026, 3, 4, 5, 6),
    );

    final json = excerpt.toJson();

    expect(json['excerpt_at'], '2025-01-02T03:04:00.000Z');
    expect(json['created_at'], '2026-02-03T04:05:00.000Z');
    expect(json['updated_at'], '2026-03-04T05:06:00.000Z');
  });
}
