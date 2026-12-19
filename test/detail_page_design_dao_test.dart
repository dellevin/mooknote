import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/data/detail_page/detail_page_design_dao.dart';
import 'package:mooknote/data/detail_page/detail_page_activation_normalizer.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/services/sync/incremental/inc_entities.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestPathProvider extends PathProviderPlatform {
  _TestPathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Database db;
  late DetailPageDesignDao dao;
  late Directory tempDir;
  late PathProviderPlatform originalPathProvider;
  late String databasePath;

  DetailPageDesign design(String id, String mediaType) {
    final createdAt =
        DateTime.utc(2026, 1, 1).add(Duration(minutes: id.length));
    return DetailPageDesign.template(
      id: id,
      mediaType: mediaType,
      name: id,
      style: DetailPageModuleStyle.standard,
      createdAt: createdAt,
    );
  }

  Future<Database> openFreshDatabase() async {
    await DatabaseHelper.instance.close();
    final file = File(databasePath);
    if (await file.exists()) await file.delete();
    return DatabaseHelper.instance.database;
  }

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('mooknote-db-test-');
    databasePath = p.join(tempDir.path, 'mooknote.db');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(tempDir.path);
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPathProvider;
    await tempDir.delete(recursive: true);
  });

  group('detail_page_designs schema', () {
    test('new databases contain the current schema and indexes', () async {
      db = await openFreshDatabase();

      expect(await db.getVersion(), DatabaseHelper.databaseVersion);
      final columns =
          await db.rawQuery('PRAGMA table_info(detail_page_designs)');
      final byName = {
        for (final column in columns) column['name'] as String: column,
      };
      expect(byName.keys, {
        'id',
        'media_type',
        'name',
        'modules_json',
        'content_layout',
        'theme',
        'is_active',
        'created_at',
        'updated_at',
        'is_deleted',
      });
      expect(byName['id'], containsPair('type', 'TEXT'));
      expect(byName['id'], containsPair('notnull', 0));
      expect(byName['id'], containsPair('dflt_value', null));
      expect(byName['id'], containsPair('pk', 1));
      for (final name in [
        'media_type',
        'name',
        'modules_json',
        'created_at',
        'updated_at',
      ]) {
        expect(byName[name], containsPair('type', 'TEXT'));
        expect(byName[name], containsPair('notnull', 1));
        expect(byName[name], containsPair('dflt_value', null));
        expect(byName[name], containsPair('pk', 0));
      }
      expect(
          byName['content_layout'], containsPair('dflt_value', "'vertical'"));
      expect(byName['theme'], containsPair('dflt_value', "'minimal'"));
      for (final name in ['is_active', 'is_deleted']) {
        expect(byName[name], containsPair('type', 'INTEGER'));
        expect(byName[name], containsPair('notnull', 1));
        expect(byName[name], containsPair('dflt_value', '0'));
        expect(byName[name], containsPair('pk', 0));
      }

      final indexes = await db.rawQuery(
        "SELECT name, sql FROM sqlite_master WHERE type = 'index' "
        "AND tbl_name = 'detail_page_designs'",
      );
      expect(
        indexes.map((index) => index['name']),
        containsAll([
          'idx_detail_page_designs_media_type',
          'idx_detail_page_designs_active',
        ]),
      );
      expect(
        indexes.singleWhere(
          (index) => index['name'] == 'idx_detail_page_designs_active',
        )['sql'],
        contains('WHERE is_active = 1 AND is_deleted = 0'),
      );
    });

    test('partial unique index rejects a second active design', () async {
      db = await openFreshDatabase();
      await db.insert(
        'detail_page_designs',
        design('movie-1', DetailPageMediaType.movie)
            .copyWith(isActive: true)
            .toJson(),
      );

      await expectLater(
        db.insert(
          'detail_page_designs',
          design('movie-2', DetailPageMediaType.movie)
              .copyWith(isActive: true)
              .toJson(),
        ),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('upgrades v63 designs to vertical content layout', () async {
      await DatabaseHelper.instance.close();
      final file = File(databasePath);
      if (await file.exists()) await file.delete();
      final oldDb = await databaseFactoryFfi.openDatabase(
        databasePath,
        options: OpenDatabaseOptions(
          version: 63,
          onCreate: (database, _) async {
            await database.execute('''
              CREATE TABLE detail_page_designs (
                id TEXT PRIMARY KEY,
                media_type TEXT NOT NULL,
                name TEXT NOT NULL,
                modules_json TEXT NOT NULL,
                is_active INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL,
                is_deleted INTEGER NOT NULL DEFAULT 0
              )
            ''');
            await database.insert('detail_page_designs', {
              'id': 'old-design',
              'media_type': 'movie',
              'name': 'Old Design',
              'modules_json': '[]',
              'is_active': 1,
              'created_at': '2026-01-01T00:00:00.000Z',
              'updated_at': '2026-01-01T00:00:00.000Z',
              'is_deleted': 0,
            });
          },
        ),
      );
      await oldDb.close();

      db = await DatabaseHelper.instance.database;

      expect(await db.getVersion(), DatabaseHelper.databaseVersion);
      final rows = await db.query(
        'detail_page_designs',
        where: 'id = ?',
        whereArgs: ['old-design'],
      );
      expect(rows, hasLength(1));
      expect(rows.single['content_layout'], 'vertical');
    });

    test('upgrades v62 to v63 without losing an existing row', () async {
      await DatabaseHelper.instance.close();
      final file = File(databasePath);
      if (await file.exists()) await file.delete();
      final oldDb = await databaseFactoryFfi.openDatabase(
        databasePath,
        options: OpenDatabaseOptions(
          version: 62,
          onCreate: (database, _) async {
            await database.execute(
              'CREATE TABLE preserved_rows (id TEXT PRIMARY KEY, value TEXT)',
            );
            await database.insert(
              'preserved_rows',
              {'id': 'keep-me', 'value': 'from-v62'},
            );
          },
        ),
      );
      await oldDb.close();

      db = await DatabaseHelper.instance.database;

      expect(await db.getVersion(), DatabaseHelper.databaseVersion);
      expect(
        await db.query('preserved_rows'),
        [
          {'id': 'keep-me', 'value': 'from-v62'},
        ],
      );
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
        ['detail_page_designs'],
      );
      expect(tables, hasLength(1));
    });
  });

  group('DetailPageDesignDao', () {
    setUp(() async {
      db = await openFreshDatabase();
      dao = DetailPageDesignDao();
    });

    test('auto-activates only the first design of each media type', () async {
      await dao.createDesign(
        design('movie-1', DetailPageMediaType.movie).copyWith(isActive: false),
      );
      await dao.createDesign(
        design('movie-2', DetailPageMediaType.movie).copyWith(isActive: true),
      );
      await dao.createDesign(design('book-1', DetailPageMediaType.book));

      final movies = await dao.getDesignsForType(DetailPageMediaType.movie);
      expect(movies.map((item) => item.isActive), [isTrue, isFalse]);
      expect(
        (await dao.getActiveDesign(DetailPageMediaType.movie))?.id,
        'movie-1',
      );
      expect(
        (await dao.getActiveDesign(DetailPageMediaType.book))?.id,
        'book-1',
      );
    });

    test('clears activation without deleting designs', () async {
      await dao.createDesign(design('movie-1', DetailPageMediaType.movie));
      await dao.createDesign(design('movie-2', DetailPageMediaType.movie));
      await dao.createDesign(design('book-1', DetailPageMediaType.book));

      await dao.clearActiveDesign(DetailPageMediaType.movie);

      expect(await dao.getActiveDesign(DetailPageMediaType.movie), isNull);
      final movies = await dao.getDesignsForType(DetailPageMediaType.movie);
      expect(movies.map((item) => item.id), ['movie-1', 'movie-2']);
      expect(movies.every((item) => !item.isActive), isTrue);
      expect(
        (await dao.getActiveDesign(DetailPageMediaType.book))?.id,
        'book-1',
      );
    });

    test('switches activation atomically and isolates media types', () async {
      await dao.createDesign(design('movie-1', DetailPageMediaType.movie));
      await dao.createDesign(design('movie-2', DetailPageMediaType.movie));
      await dao.createDesign(design('book-1', DetailPageMediaType.book));

      await dao.setActiveDesign(DetailPageMediaType.movie, 'movie-2');

      final activeMovies = await db.query(
        'detail_page_designs',
        where: 'media_type = ? AND is_active = 1 AND is_deleted = 0',
        whereArgs: [DetailPageMediaType.movie],
      );
      expect(activeMovies.map((row) => row['id']), ['movie-2']);
      expect(
        (await dao.getActiveDesign(DetailPageMediaType.book))?.id,
        'book-1',
      );

      await expectLater(
        dao.setActiveDesign(DetailPageMediaType.movie, 'book-1'),
        throwsArgumentError,
      );
      expect(
        (await dao.getActiveDesign(DetailPageMediaType.movie))?.id,
        'movie-2',
      );
    });

    test('ordinary updates cannot bypass constraints and advance UTC time',
        () async {
      await dao.createDesign(design('movie-1', DetailPageMediaType.movie));
      await dao.createDesign(design('movie-2', DetailPageMediaType.movie));
      final second =
          (await dao.getDesignsForType(DetailPageMediaType.movie))[1];
      final previousUpdatedAt = DateTime.utc(2100);
      await db.update(
        'detail_page_designs',
        {'updated_at': previousUpdatedAt.toIso8601String()},
        where: 'id = ?',
        whereArgs: [second.id],
      );

      await dao.updateDesign(second.copyWith(
        name: 'renamed',
        isActive: true,
        isDeleted: true,
        updatedAt: DateTime.utc(2000),
      ));

      final row = (await db.query(
        'detail_page_designs',
        where: 'id = ?',
        whereArgs: ['movie-2'],
      ))
          .single;
      final storedUpdatedAt = DateTime.parse(row['updated_at'] as String);
      expect(row['name'], 'renamed');
      expect(row['is_active'], 0);
      expect(row['is_deleted'], 0);
      expect(storedUpdatedAt.isUtc, isTrue);
      expect(storedUpdatedAt.isAfter(previousUpdatedAt), isTrue);
      expect(row['updated_at'], endsWith('Z'));

      await expectLater(
        dao.updateDesign(second.copyWith(mediaType: DetailPageMediaType.book)),
        throwsArgumentError,
      );
    });

    test('activation advances beyond the maximum future timestamp', () async {
      await dao.createDesign(design('movie-1', DetailPageMediaType.movie));
      await dao.createDesign(design('movie-2', DetailPageMediaType.movie));
      final future = DateTime.utc(2200, 1, 1);
      await db.update(
        'detail_page_designs',
        {'updated_at': future.toIso8601String()},
        where: 'id = ?',
        whereArgs: ['movie-1'],
      );

      await dao.setActiveDesign(DetailPageMediaType.movie, 'movie-2');

      final target = (await db.query('detail_page_designs',
              where: 'id = ?', whereArgs: ['movie-2']))
          .single;
      final other = (await db.query('detail_page_designs',
              where: 'id = ?', whereArgs: ['movie-1']))
          .single;
      final targetTime = DateTime.parse(target['updated_at'] as String);
      expect(targetTime.isAfter(future), isTrue);
      expect(
        targetTime.isAfter(DateTime.parse(other['updated_at'] as String)),
        isTrue,
      );
      expect(target['updated_at'], endsWith('Z'));
    });

    test('protects active designs and soft-deletes inactive designs', () async {
      await dao.createDesign(design('movie-1', DetailPageMediaType.movie));
      await dao.createDesign(design('movie-2', DetailPageMediaType.movie));

      await expectLater(
        dao.deleteDesign(DetailPageMediaType.movie, 'movie-1'),
        throwsStateError,
      );
      await dao.deleteDesign(DetailPageMediaType.movie, 'movie-2');

      expect(
        await dao.getDesignsForType(DetailPageMediaType.movie),
        hasLength(1),
      );
      final deleted = (await db.query(
        'detail_page_designs',
        where: 'id = ?',
        whereArgs: ['movie-2'],
      ))
          .single;
      expect(deleted['is_deleted'], 1);
      expect(deleted['is_active'], 0);
    });

    test('rejects unsupported media types', () async {
      await expectLater(dao.getDesignsForType('note'), throwsArgumentError);
      await expectLater(
        dao.setActiveDesign('note', 'missing'),
        throwsArgumentError,
      );
      await expectLater(
        dao.deleteDesign('note', 'missing'),
        throwsArgumentError,
      );
    });
  });

  test('incremental and LAN registry includes detail page designs', () {
    final spec = IncEntities.specOf('detail_page_designs');
    expect(spec, isNotNull);
    expect(spec!.tsColumn, 'updated_at');
  });

  group('detail page activation normalization', () {
    setUp(() async {
      db = await openFreshDatabase();
    });

    test('newer synced activation wins without violating the unique index',
        () async {
      final old = design('movie-old', DetailPageMediaType.movie).copyWith(
        isActive: true,
        updatedAt: DateTime.utc(2026, 1, 1),
      );
      final incoming = design('movie-new', DetailPageMediaType.movie).copyWith(
        isActive: true,
        updatedAt: DateTime.utc(2026, 1, 2),
      );
      await db.insert('detail_page_designs', old.toJson());

      final prepared = await DetailPageActivationNormalizer.prepareIncoming(
        db,
        incoming.toJson(),
      );
      await db.insert('detail_page_designs', prepared,
          conflictAlgorithm: ConflictAlgorithm.replace);

      final active = await db.query('detail_page_designs',
          where: 'media_type = ? AND is_active = 1',
          whereArgs: [DetailPageMediaType.movie]);
      expect(active.single['id'], 'movie-new');
    });

    test('normalization preserves an intentional zero-active state', () async {
      final first = design('movie-a', DetailPageMediaType.movie)
          .copyWith(isActive: false)
          .toJson()
        ..['updated_at'] = '2026-01-01T00:00:00.1Z';
      final second = design('movie-b', DetailPageMediaType.movie)
          .copyWith(isActive: false)
          .toJson()
        ..['updated_at'] = '2026-01-01T00:00:00.010000Z';
      await db.insert('detail_page_designs', first);
      await db.insert('detail_page_designs', second);

      await db.transaction(DetailPageActivationNormalizer.normalize);

      final rows = await db.query('detail_page_designs');
      expect(rows.where((row) => row['is_active'] == 1), isEmpty);
    });

    test('failed synced insert rolls back the previous activation repair',
        () async {
      final originalTimestamp = DateTime.utc(2026, 1, 1).toIso8601String();
      await db.insert(
        'detail_page_designs',
        design('movie-old', DetailPageMediaType.movie)
            .copyWith(
              isActive: true,
              updatedAt: DateTime.parse(originalTimestamp),
            )
            .toJson(),
      );
      final incoming = design('movie-new', DetailPageMediaType.movie)
          .copyWith(
            isActive: true,
            updatedAt: DateTime.utc(2026, 1, 2),
          )
          .toJson()
        ..remove('name');

      await expectLater(
        db.transaction((txn) async {
          final prepared = await DetailPageActivationNormalizer.prepareIncoming(
              txn, incoming);
          await txn.insert('detail_page_designs', prepared);
        }),
        throwsA(isA<DatabaseException>()),
      );

      final old = (await db.query('detail_page_designs',
              where: 'id = ?', whereArgs: ['movie-old']))
          .single;
      expect(old['is_active'], 1);
      expect(old['updated_at'], originalTimestamp);
      expect(
          await db.query('detail_page_designs',
              where: 'id = ?', whereArgs: ['movie-new']),
          isEmpty);
    });

    test('equal-timestamp activations converge regardless of arrival order',
        () async {
      final timestamp = DateTime.utc(2026, 1, 2);

      Future<String> merge(String firstId, String secondId) async {
        db = await openFreshDatabase();
        await db.insert(
          'detail_page_designs',
          design(firstId, DetailPageMediaType.movie)
              .copyWith(isActive: true, updatedAt: timestamp)
              .toJson(),
        );
        await db.transaction((txn) async {
          final prepared = await DetailPageActivationNormalizer.prepareIncoming(
            txn,
            design(secondId, DetailPageMediaType.movie)
                .copyWith(isActive: true, updatedAt: timestamp)
                .toJson(),
          );
          await txn.insert('detail_page_designs', prepared);
          await DetailPageActivationNormalizer.normalize(txn);
        });
        return (await db.query('detail_page_designs',
                columns: ['id'], where: 'is_active = 1'))
            .single['id'] as String;
      }

      expect(await merge('movie-b', 'movie-a'), 'movie-a');
      expect(await merge('movie-a', 'movie-b'), 'movie-a');
    });

    test('older activation loses and equal timestamps use the smallest id',
        () async {
      final timestamp = DateTime.utc(2026, 1, 2);
      await db.insert(
        'detail_page_designs',
        design('movie-b', DetailPageMediaType.movie)
            .copyWith(isActive: true, updatedAt: timestamp)
            .toJson(),
      );

      final older = await DetailPageActivationNormalizer.prepareIncoming(
        db,
        design('movie-z', DetailPageMediaType.movie)
            .copyWith(
              isActive: true,
              updatedAt: DateTime.utc(2026, 1, 1),
            )
            .toJson(),
      );
      expect(older['is_active'], 0);

      final tieWinner = await DetailPageActivationNormalizer.prepareIncoming(
        db,
        design('movie-a', DetailPageMediaType.movie)
            .copyWith(isActive: true, updatedAt: timestamp)
            .toJson(),
      );
      await db.insert('detail_page_designs', tieWinner);
      expect(
        (await db.query('detail_page_designs', where: 'is_active = 1'))
            .single['id'],
        'movie-a',
      );
    });
  });
}
