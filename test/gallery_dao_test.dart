import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/data/gallery/gallery_dao.dart';
import 'package:mooknote/models/data_models.dart';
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
  late Database db;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('mooknote-gallery-test-');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(tempDir.path);
    db = await DatabaseHelper.instance.database;
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPathProvider;
    await tempDir.delete(recursive: true);
  });

  test('gallery includes person avatar, posters, and character images',
      () async {
    final now = DateTime.utc(2026, 12, 11);
    await db.insert(
      'movies',
      Movie(
        id: 'gallery-movie',
        title: 'Gallery Movie',
        posterPath: '/images/movie.jpg',
        status: 'want_to_watch',
        createdAt: now,
        updatedAt: now,
      ).toJson(),
    );
    await db.insert(
      'people',
      Person(
        id: 'gallery-person',
        name: 'Gallery Person',
        photoPath: '/images/person.jpg',
        photoPaths: const ['/images/person-poster.jpg'],
        createdAt: now,
        updatedAt: now,
      ).toJson(),
    );
    await db.insert(
      'movie_characters',
      MovieCharacter(
        id: 'gallery-character',
        movieId: 'gallery-movie',
        name: 'Gallery Character',
        imagePath: '/images/character.jpg',
        createdAt: now,
        updatedAt: now,
      ).toJson(),
    );

    final items = await GalleryDao().getAllImages();

    expect(items.map((item) => item.path), contains('/images/movie.jpg'));
    expect(items.map((item) => item.path), contains('/images/character.jpg'));
    expect(items.map((item) => item.path), contains('/images/person.jpg'));
    expect(
      items.map((item) => item.path),
      contains('/images/person-poster.jpg'),
    );
    expect(
      items.any((item) =>
          item.path == '/images/person.jpg' &&
          item.category == 'person_photo' &&
          item.entityType == 'person'),
      isTrue,
    );
    expect(
      items.any((item) =>
          item.path == '/images/person-poster.jpg' &&
          item.category == 'person_poster' &&
          item.entityType == 'person'),
      isTrue,
    );
  });
}
