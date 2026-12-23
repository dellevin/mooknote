import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/models/data_models.dart';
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

  late Directory tempDir;
  late PathProviderPlatform originalPaths;
  final now = DateTime.utc(2026, 12, 18);

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('mooknote-lazy-load-');
    originalPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPaths(tempDir.path);
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();

    final db = await DatabaseHelper.instance.database;
    await db.insert(
      'movies',
      Movie(
        id: 'movie-1',
        title: 'Movie',
        status: 'watched',
        createdAt: now,
        updatedAt: now,
      ).toJson(),
    );
    await db.insert(
      'books',
      Book(
        id: 'book-1',
        title: 'Book',
        status: 'read',
        createdAt: now,
        updatedAt: now,
      ).toJson(),
    );
    await db.insert(
      'notes',
      Note(
        id: 'note-1',
        title: 'Note',
        content: 'Content',
        createdAt: now,
        updatedAt: now,
      ).toJson(),
    );
    await db.insert(
      'games',
      Game(
        id: 'game-1',
        title: 'Game',
        status: 'completed',
        createdAt: now,
        updatedAt: now,
      ).toJson(),
    );
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPaths;
    await tempDir.delete(recursive: true);
  });

  test('lightweight initialization keeps main tables out of memory', () async {
    final provider = AppProvider();

    await provider.initDatabase(preloadMedia: false);

    expect(provider.movies, isEmpty);
    expect(provider.books, isEmpty);
    expect(provider.notes, isEmpty);
    expect(provider.games, isEmpty);
    expect(provider.people, isEmpty);
    expect(provider.movieTotal, 1);
    expect(provider.bookTotal, 1);
    expect(provider.noteTotal, 1);
    expect(provider.gameTotal, 1);
  });

  test('concurrent domain loads share one future and return complete data',
      () async {
    final provider = AppProvider();
    await provider.initDatabase(preloadMedia: false);

    final first = provider.ensureMoviesLoaded();
    final second = provider.ensureMoviesLoaded();

    expect(identical(first, second), isTrue);
    await Future.wait([first, second]);
    expect(provider.movies.map((movie) => movie.id), ['movie-1']);
  });

  test('writes update counts without creating a partial global list', () async {
    final provider = AppProvider();
    await provider.initDatabase(preloadMedia: false);

    await provider.addNote(Note(
      id: 'note-2',
      title: 'Another note',
      content: 'More content',
      createdAt: now,
      updatedAt: now,
    ));

    expect(provider.noteTotal, 2);
    expect(provider.notes, isEmpty);

    await provider.ensureNotesLoaded();
    expect(provider.notes.map((note) => note.id).toSet(), {'note-1', 'note-2'});
  });

  test('aggregate data is evicted after its final lease is released', () async {
    final provider = AppProvider();
    await provider.initDatabase(preloadMedia: false);

    final first = await provider.acquireMediaData({
      MediaDataDomain.movies,
      MediaDataDomain.notes,
    });
    final second = await provider.acquireMediaData({MediaDataDomain.movies});

    expect(provider.movies, isNotEmpty);
    expect(provider.notes, isNotEmpty);

    first.release();
    expect(provider.movies, isNotEmpty);
    expect(provider.notes, isEmpty);
    expect(provider.noteTotal, 2);

    second.release();
    expect(provider.movies, isEmpty);
    expect(provider.movieTotal, 1);
  });

  test('preloaded mode retains full data after a lease is released', () async {
    final provider = AppProvider();
    await provider.initDatabase();

    final lease = await provider.acquireMediaData({MediaDataDomain.movies});
    lease.release();

    expect(provider.movies, isNotEmpty);
  });
}
