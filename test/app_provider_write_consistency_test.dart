import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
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
  late PathProviderPlatform originalPathProvider;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('mooknote-write-test-');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(tempDir.path);
    await DatabaseHelper.instance.database;
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPathProvider;
    await tempDir.delete(recursive: true);
  });

  test('zero-row main record update reports a conflict', () async {
    final now = DateTime.utc(2026, 12, 13);
    final provider = AppProvider();

    await expectLater(
      provider.updateMovie(Movie(
        id: 'missing-movie',
        title: 'Missing',
        status: 'watched',
        createdAt: now,
        updatedAt: now,
      )),
      throwsA(isA<RecordNotFoundException>()),
    );
  });

  test('soft-deleted records are reported as conflicts', () async {
    final now = DateTime.utc(2026, 12, 13);
    final movie = Movie(
      id: 'deleted-movie',
      title: 'Original',
      status: 'watched',
      createdAt: now,
      updatedAt: now,
    );
    final db = await DatabaseHelper.instance.database;
    await db.insert('movies', movie.toJson());
    await db.update(
      'movies',
      {'is_deleted': 1},
      where: 'id = ?',
      whereArgs: [movie.id],
    );

    await expectLater(
      AppProvider().updateMovie(movie.copyWith(title: 'Stale edit')),
      throwsA(isA<RecordNotFoundException>()),
    );

    final row = (await db.query(
      'movies',
      where: 'id = ?',
      whereArgs: [movie.id],
    ))
        .single;
    expect(row['is_deleted'], 1);
    expect(row['title'], 'Original');
  });

  test('child insert rejects a missing parent without leaving an orphan',
      () async {
    final now = DateTime.utc(2026, 12, 13);
    final chapter = BookChapter(
      id: 'orphan-chapter',
      bookId: 'missing-book',
      chapterNo: 1,
      createdAt: now,
      updatedAt: now,
    );

    await expectLater(
      AppProvider().addBookChapter(chapter),
      throwsA(isA<RecordNotFoundException>()),
    );

    final db = await DatabaseHelper.instance.database;
    expect(
      await db.query(
        'book_chapters',
        where: 'id = ?',
        whereArgs: [chapter.id],
      ),
      isEmpty,
    );
  });

  test('game and completion writes roll back together', () async {
    final now = DateTime.utc(2026, 12, 13);
    final provider = AppProvider();
    final game = Game(
      id: 'transaction-game',
      title: 'Transaction Game',
      status: 'completed',
      createdAt: now,
      updatedAt: now,
    );

    await expectLater(
      provider.saveGameWithCompletions(
        game: game,
        isNew: true,
        completions: [
          GameCompletion(
            id: 'missing-completion',
            gameId: game.id,
            completionDate: now,
            createdAt: now,
            updatedAt: now,
          ),
        ],
        removedCompletionIds: const {},
        now: now,
      ),
      throwsA(isA<RecordNotFoundException>()),
    );

    final db = await DatabaseHelper.instance.database;
    expect(
      await db.query('games', where: 'id = ?', whereArgs: [game.id]),
      isEmpty,
    );

    await provider.saveGameWithCompletions(
      game: game,
      isNew: true,
      completions: [
        GameCompletion(
          id: '',
          gameId: '',
          completionDate: now,
          createdAt: now,
          updatedAt: now,
        ),
      ],
      removedCompletionIds: const {},
      now: now,
    );

    expect(
      await db.query('games', where: 'id = ?', whereArgs: [game.id]),
      hasLength(1),
    );
    expect(
      await db.query(
        'game_completions',
        where: 'game_id = ?',
        whereArgs: [game.id],
      ),
      hasLength(1),
    );
  });

  test('new game cache keeps the configured database order', () async {
    final provider = AppProvider();
    final oldTime = DateTime.utc(2024, 1, 1);
    final newTime = DateTime.utc(2027, 1, 1);
    final oldGame = Game(
      id: 'old-order-game',
      title: 'Old',
      status: 'completed',
      createdAt: oldTime,
      updatedAt: oldTime,
    );
    final newGame = Game(
      id: 'new-order-game',
      title: 'New',
      status: 'completed',
      createdAt: newTime,
      updatedAt: newTime,
    );

    await provider.addGame(oldGame);
    await provider.saveGameWithCompletions(
      game: newGame,
      isNew: true,
      completions: const [],
      removedCompletionIds: const {},
      now: newTime,
    );

    expect(
      provider.games.indexWhere((game) => game.id == newGame.id),
      lessThan(provider.games.indexWhere((game) => game.id == oldGame.id)),
    );
  });
}
