import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/book/book_chapter_dao.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/data/game/game_level_dao.dart';
import 'package:mooknote/data/movie/movie_episode_dao.dart';
import 'package:mooknote/models/progress_summary.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/media_progress_bar.dart';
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
    tempDir = await Directory.systemTemp.createTemp('mooknote-progress-test-');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(tempDir.path);
    await DatabaseHelper.instance.database;
  });

  setUp(() async {
    final db = await DatabaseHelper.instance.database;
    await db.delete('movie_episodes');
    await db.delete('book_chapters');
    await db.delete('game_levels');
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPathProvider;
    await tempDir.delete(recursive: true);
  });

  test('card progress preferences are disabled by default', () async {
    final prefs = UserPrefs();
    expect(prefs.showMovieProgress, isFalse);
    expect(prefs.showBookProgress, isFalse);
    expect(prefs.showGameProgress, isFalse);

    await prefs.setShowMovieProgress(true);
    await prefs.setShowBookProgress(true);
    await prefs.setShowGameProgress(true);

    expect(prefs.showMovieProgress, isTrue);
    expect(prefs.showBookProgress, isTrue);
    expect(prefs.showGameProgress, isTrue);
  });

  test('DAOs batch completed and total progress by parent id', () async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.utc(2026, 12, 20).toIso8601String();

    Future<void> insertRows(
      String table,
      String parentColumn,
      String doneColumn,
      String parentId,
    ) async {
      for (var i = 1; i <= 3; i++) {
        await db.insert(table, {
          'id': '$table-$i',
          parentColumn: parentId,
          doneColumn: i <= 2 ? 1 : 0,
          'is_deleted': i == 3 ? 1 : 0,
          'created_at': now,
          'updated_at': now,
        });
      }
    }

    await insertRows('movie_episodes', 'movie_id', 'watched', 'movie-one');
    await insertRows('book_chapters', 'book_id', 'read', 'book-one');
    await insertRows('game_levels', 'game_id', 'cleared', 'game-one');

    final movie = await MovieEpisodeDao()
        .getProgressSummaries(['movie-one', 'movie-empty']);
    final book =
        await BookChapterDao().getProgressSummaries(['book-one', 'book-empty']);
    final game =
        await GameLevelDao().getProgressSummaries(['game-one', 'game-empty']);

    expect(movie['movie-one']?.done, 2);
    expect(movie['movie-one']?.total, 2);
    expect(movie.containsKey('movie-empty'), isFalse);
    expect(book['book-one']?.done, 2);
    expect(book['book-one']?.total, 2);
    expect(book.containsKey('book-empty'), isFalse);
    expect(game['game-one']?.done, 2);
    expect(game['game-one']?.total, 2);
    expect(game.containsKey('game-empty'), isFalse);
  });

  test('provider caches page progress summaries', () async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.utc(2026, 12, 20).toIso8601String();
    await db.insert('movie_episodes', {
      'id': 'movie-episode-one',
      'movie_id': 'movie-one',
      'watched': 1,
      'created_at': now,
      'updated_at': now,
    });
    await db.insert('movie_episodes', {
      'id': 'movie-episode-two',
      'movie_id': 'movie-one',
      'watched': 0,
      'created_at': now,
      'updated_at': now,
    });

    final provider = AppProvider();
    await provider.loadMovieProgressSummaries(['movie-one', 'movie-empty']);

    expect(provider.movieProgressSummary('movie-one')?.done, 1);
    expect(provider.movieProgressSummary('movie-one')?.total, 2);
    expect(provider.movieProgressSummary('movie-empty'), ProgressSummary.zero);
  });

  testWidgets('compact progress bar shows the completed fraction',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: MediaProgressBar(
          summary: ProgressSummary(done: 3, total: 12),
        ),
      ),
    ));

    final indicator = tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(indicator.value, 0.25);
    expect(find.text('3/12'), findsOneWidget);
    expect(find.textContaining('分集'), findsNothing);
  });

  testWidgets('compact progress bar hides zero-total summaries',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: MediaProgressBar(
          summary: ProgressSummary.zero,
        ),
      ),
    ));

    expect(find.byType(LinearProgressIndicator), findsNothing);
  });
}
