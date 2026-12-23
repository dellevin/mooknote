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
    tempDir =
        await Directory.systemTemp.createTemp('mooknote-person-link-test-');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(tempDir.path);
    await DatabaseHelper.instance.database;
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPathProvider;
    await tempDir.delete(recursive: true);
  });

  test('refresh links a unique alias and merges an ambiguous name', () async {
    final provider = AppProvider();
    final now = DateTime.utc(2026, 12, 15);
    final canonical = Person(
      id: 'person-canonical',
      name: '亚瑟·高登',
      alternateNames: const ['Arthur Golden'],
      createdAt: now,
      updatedAt: now,
    );
    await provider.addPerson(canonical);
    await provider.addMovie(Movie(
      id: 'movie-unique-alias',
      title: 'Unique Alias',
      status: 'watched',
      directors: const ['Arthur Golden'],
      createdAt: now,
      updatedAt: now,
    ));

    final uniqueResult = await provider.refreshPersonRelations();
    final uniqueLinks = await provider.getMoviePeople('movie-unique-alias');

    expect(uniqueResult.newPersons, 0);
    expect(uniqueResult.newRelations, 1);
    expect(uniqueResult.conflicts, 0);
    expect(uniqueLinks.single.personId, canonical.id);
    final movieWorks = await provider.loadPersonMovieWorks(canonical.id);
    expect(movieWorks.relations.single.movieId, 'movie-unique-alias');
    expect(movieWorks.works.single.title, 'Unique Alias');

    await provider.addPerson(Person(
      id: 'person-duplicate-name',
      name: 'A. Golden',
      alternateNames: const ['Arthur Golden', '亚瑟·高登'],
      occupation: const ['作者'],
      createdAt: now,
      updatedAt: now,
    ));
    await provider.addMovie(Movie(
      id: 'movie-ambiguous-name',
      title: 'Ambiguous Name',
      status: 'watched',
      directors: const ['Arthur Golden'],
      createdAt: now,
      updatedAt: now,
    ));

    final ambiguousResult = await provider.refreshPersonRelations();
    final ambiguousLinks =
        await provider.getMoviePeople('movie-ambiguous-name');

    expect(ambiguousResult.newPersons, 0);
    expect(ambiguousResult.newRelations, 0);
    expect(ambiguousResult.conflicts, 1);
    expect(ambiguousLinks, isEmpty);
    expect(provider.people, hasLength(2));
    expect(provider.findDuplicatePeople(), hasLength(1));

    await provider.saveMoviePeople('movie-ambiguous-name', [
      MoviePerson(
        id: 'duplicate-person-link',
        movieId: 'movie-ambiguous-name',
        personId: 'person-duplicate-name',
        roleType: 'director',
      ),
    ]);
    await provider.mergePeople(
      canonical.id,
      const ['person-duplicate-name'],
    );

    final mergedPerson = provider.people.single;
    final migratedLinks = await provider.getMoviePeople('movie-ambiguous-name');
    final db = await DatabaseHelper.instance.database;
    final tombstones = await db.query(
      'sync_tombstones',
      where: 'entity_id = ? AND entity_type = ?',
      whereArgs: ['person-duplicate-name', 'people'],
    );

    expect(mergedPerson.id, canonical.id);
    expect(mergedPerson.alternateNames,
        containsAll(['Arthur Golden', 'A. Golden']));
    expect(mergedPerson.alternateNames, isNot(contains('亚瑟·高登')));
    expect(mergedPerson.occupation, contains('作者'));
    expect(migratedLinks.single.personId, canonical.id);
    expect(provider.findDuplicatePeople(), isEmpty);
    expect(tombstones, hasLength(1));

    final afterMerge = await provider.refreshPersonRelations();
    expect(afterMerge.conflicts, 0);
    expect(afterMerge.newPersons, 0);

    await provider.addBook(Book(
      id: 'book-batch-refresh',
      title: 'Batch Book',
      status: 'read',
      authors: const ['Arthur Golden'],
      createdAt: now,
      updatedAt: now,
    ));
    await provider.addGame(Game(
      id: 'game-batch-refresh',
      title: 'Batch Game',
      status: 'completed',
      developer: const ['Arthur Golden'],
      createdAt: now,
      updatedAt: now,
    ));

    final bulkResult = await provider.refreshPersonRelations();
    expect(bulkResult.newPersons, 0);
    expect(bulkResult.newRelations, 2);
    expect(
      (await provider.getBookPeople('book-batch-refresh')).single.personId,
      canonical.id,
    );
    expect(
      (await provider.getGamePeople('game-batch-refresh')).single.personId,
      canonical.id,
    );
    final bookWorks = await provider.loadPersonBookWorks(canonical.id);
    final gameWorks = await provider.loadPersonGameWorks(canonical.id);
    expect(
        bookWorks.works.map((book) => book.id), contains('book-batch-refresh'));
    expect(
        gameWorks.works.map((game) => game.id), contains('game-batch-refresh'));

    final idempotentResult = await provider.refreshPersonRelations();
    expect(idempotentResult.newPersons, 0);
    expect(idempotentResult.newRelations, 0);
  });
}
