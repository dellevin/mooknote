import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/services/server_export_service.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _TestPathProvider extends PathProviderPlatform {
  _TestPathProvider(this.root);

  final Directory root;
  String get documents => p.join(root.path, 'documents');

  @override
  Future<String?> getApplicationDocumentsPath() async => documents;

  @override
  Future<String?> getTemporaryPath() async => p.join(root.path, 'temp');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late _TestPathProvider pathProvider;
  late PathProviderPlatform originalPathProvider;
  late Database db;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    root = await Directory.systemTemp.createTemp('mooknote-export-test-');
    pathProvider = _TestPathProvider(root);
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = pathProvider;
    await Directory(pathProvider.documents).create(recursive: true);
    await Directory(p.join(root.path, 'temp')).create(recursive: true);
    db = await DatabaseHelper.instance.database;
  });

  setUp(() async {
    await db.delete('movies');
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPathProvider;
    await root.delete(recursive: true);
  });

  Future<File> createImage(String relative, List<int> bytes) async {
    final file = File(p.join(pathProvider.documents, relative));
    await file.create(recursive: true);
    await file.writeAsBytes(bytes);
    return file;
  }

  test('estimate includes only existing covers of active records', () async {
    final cover =
        await createImage('images/movies/active/cover.jpg', [1, 2, 3]);
    await createImage('images/movies/active/posterimgs/wall.jpg', [4, 5, 6, 7]);
    await createImage('images/movies/deleted/cover.jpg', [8, 9]);
    final now = DateTime.now().toIso8601String();
    for (final movie in const [
      ('active', 0, 'images/movies/active/cover.jpg'),
      ('missing', 0, 'images/movies/missing/cover.jpg'),
      ('deleted', 1, 'images/movies/deleted/cover.jpg'),
    ]) {
      await db.insert('movies', {
        'id': movie.$1,
        'title': movie.$1,
        'status': 'want_to_watch',
        'category': 'movie',
        'poster_path': movie.$3,
        'is_deleted': movie.$2,
        'created_at': now,
        'updated_at': now,
      });
    }

    final estimate = await ServerExportService.estimate('movies');

    expect(estimate.records, 2);
    expect(estimate.images, 1);
    expect(estimate.imageBytes, 3);
    expect(estimate.isLarge, isFalse);
    expect(await cover.exists(), isTrue);
  });

  test('isolate packing reports progress and stores only selected images',
      () async {
    final cover = await createImage('images/movies/active/cover.jpg', [1, 2]);
    final wall =
        await createImage('images/movies/active/posterimgs/wall.jpg', [3]);
    final dbPath = await DatabaseHelper.instance.databasePath;
    final progress = <(int, int, int)>[];

    final zipPath = await ServerExportService.packArchiveForTest(
      dbPath: dbPath!,
      imagePaths: [cover.path],
      tempDirPath: p.join(root.path, 'temp'),
      onProgress: (processed, total, bytes) =>
          progress.add((processed, total, bytes)),
    );

    final archive = ZipDecoder().decodeBytes(await File(zipPath).readAsBytes());
    final names = archive.files.map((file) => file.name).toSet();
    expect(names, contains('mooknote.db'));
    expect(names, contains('images/movies/active/cover.jpg'));
    expect(names, isNot(contains('images/movies/active/posterimgs/wall.jpg')));
    expect(progress.last.$1, 1);
    expect(progress.last.$2, 1);
    expect(progress.last.$3, 2);
    expect(await wall.exists(), isTrue);
    await File(zipPath).delete();
  });
}
