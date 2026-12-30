import 'dart:io';
import 'package:flutter/foundation.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/progress/progress_pages.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late PathProviderPlatform originalPaths;
  late Database db;
  final initialTime = DateTime.utc(2024);

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    directory = await Directory.systemTemp.createTemp('progress-batch-');
    originalPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPaths(directory.path);
    db = await DatabaseHelper.instance.database;
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    for (final table in [
      'movie_episodes',
      'book_chapters',
      'game_levels',
      'movies',
      'books',
      'games'
    ]) {
      await db.delete(table);
    }
  });
  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPaths;
    await directory.delete(recursive: true);
  });

  void register<T>(String kind, ProgressConfig<T> config, String parentTable,
      String childTable, Map<String, dynamic> parent) {
    T make(int index) => config.create(
          id: '$kind-$index',
          parentId: kind,
          seq: index + 1,
          title: 'title-$index',
          done: false,
          date: index == 0 ? initialTime : null,
          rating: index == 0 ? 8.0 : null,
          review: 'review-$index',
          images: const [],
          createdAt: initialTime,
          updatedAt: initialTime,
        );

    test('$kind writes and marks 9999 records with one notification', () async {
      await db.insert(parentTable, parent);
      final provider = AppProvider();
      addTearDown(provider.dispose);
      provider.setShowMovieProgress(true);
      provider.setShowBookProgress(true);
      provider.setShowGameProgress(true);
      var notifications = 0;
      provider.addListener(() => notifications++);
      final items = List<T>.generate(9999, make);
      final timer = Stopwatch()..start();
      await config.addBatch(provider, items);
      debugPrint(
          '$kind 9999 inserts: ${timer.elapsedMilliseconds}ms (SQLite FFI)');
      expect(notifications, 1);
      final loaded = await config.load(provider, kind);
      expect(loaded.length, 9999);
      expect(config.seqOf(loaded.first), 1);
      expect(config.seqOf(loaded.last), 9999);
      final marked = [
        for (final item in loaded)
          config.edit(item,
              done: true,
              date: config.dateOf(item),
              rating: config.ratingOf(item),
              updatedAt: DateTime.now())
      ];
      notifications = 0;
      timer.reset();
      await config.updateBatch(provider, marked);
      debugPrint(
          '$kind 9999 updates: ${timer.elapsedMilliseconds}ms (SQLite FFI)');
      expect(notifications, 1);
      final result = await config.load(provider, kind);
      expect(result.length, 9999);
      expect(result.every(config.doneOf), isTrue);
      expect(
          config.dateOf(result.first)!.isAtSameMomentAs(initialTime), isTrue);
      expect(config.dateOf(result.last), isNull);
      expect(config.titleOf(result.first), 'title-0');
      expect(config.reviewOf(result.last), 'review-9998');
      expect(config.ratingOf(result.first), 8.0);
      final summary = switch (kind) {
        'movie' => provider.movieProgressSummary(kind),
        'book' => provider.bookProgressSummary(kind),
        _ => provider.gameProgressSummary(kind),
      };
      expect(summary?.done, 9999);
      expect(summary?.total, 9999);
      final parentRow = (await db.query(parentTable)).single;
      expect(parentRow['updated_at'], isNot(parent['updated_at']));
    });

    test('$kind rolls back all chunks if a later insert fails', () async {
      await db.insert(parentTable, parent);
      final provider = AppProvider();
      addTearDown(provider.dispose);
      var notifications = 0;
      provider.addListener(() => notifications++);
      final items = List<T>.generate(501, make)..add(make(0));
      await expectLater(config.addBatch(provider, items), throwsException);
      expect(await db.query(childTable), isEmpty);
      expect((await db.query(parentTable)).single['updated_at'],
          parent['updated_at']);
      expect(notifications, 0);
    });

    test('$kind rejects a missing parent', () async {
      final provider = AppProvider();
      addTearDown(provider.dispose);
      await expectLater(config.addBatch(provider, [make(0)]),
          throwsA(isA<RecordNotFoundException>()));
      expect(await db.query(childTable), isEmpty);
    });
  }

  register(
      'movie',
      ProgressConfig.movie,
      'movies',
      'movie_episodes',
      Movie(
              id: 'movie',
              title: 'Movie',
              status: 'watching',
              createdAt: initialTime,
              updatedAt: initialTime)
          .toJson());
  register(
      'book',
      ProgressConfig.book,
      'books',
      'book_chapters',
      Book(
              id: 'book',
              title: 'Book',
              status: 'reading',
              createdAt: initialTime,
              updatedAt: initialTime)
          .toJson());
  register(
      'game',
      ProgressConfig.game,
      'games',
      'game_levels',
      Game(
              id: 'game',
              title: 'Game',
              status: 'playing',
              createdAt: initialTime,
              updatedAt: initialTime)
          .toJson());
}
