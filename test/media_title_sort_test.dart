import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/book/book_dao.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/data/game/game_dao.dart';
import 'package:mooknote/data/movie/movie_dao.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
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
  late PathProviderPlatform original;
  final now = DateTime.utc(2026, 12, 17);

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('mooknote-title-sort-');
    original = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(tempDir.path);
    await DatabaseHelper.instance.database;
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = original;
    await tempDir.delete(recursive: true);
  });

  test('movie, book and game title sort is stable across pages', () async {
    final movieDao = MovieDao();
    final bookDao = BookDao();
    final gameDao = GameDao();
    for (final title in ['Zeta', '后来', '阿飞正传', 'alpha', '百川']) {
      await movieDao.insertMovie(Movie(
        id: 'movie-$title',
        title: title,
        status: 'watched',
        createdAt: now,
        updatedAt: now,
      ));
      await bookDao.insertBook(Book(
        id: 'book-$title',
        title: title,
        status: 'read',
        createdAt: now,
        updatedAt: now,
      ));
      await gameDao.insertGame(Game(
        id: 'game-$title',
        title: title,
        status: 'played',
        createdAt: now,
        updatedAt: now,
      ));
    }

    expect(
      (await movieDao.getAllMovies(sortMode: 5)).map((e) => e.title),
      ['阿飞正传', 'alpha', '百川', '后来', 'Zeta'],
    );
    expect(
      (await movieDao.getMoviesPaged(sortMode: 5, limit: 1, offset: 1))
          .single
          .title,
      'alpha',
    );
    expect(
      (await bookDao.getAllBooks(sortMode: 6)).map((e) => e.title),
      ['阿飞正传', 'alpha', '百川', '后来', 'Zeta'],
    );
    expect(
      (await bookDao.getBooksPaged(sortMode: 6, limit: 1, offset: 3))
          .single
          .title,
      '后来',
    );
    expect(
      (await gameDao.getAllGames(sortMode: 6)).map((e) => e.title),
      ['阿飞正传', 'alpha', '百川', '后来', 'Zeta'],
    );
    expect(
      (await gameDao.getGamesPaged(sortMode: 6, limit: 2, offset: 0))
          .map((e) => e.title),
      ['阿飞正传', 'alpha'],
    );
  });
}
