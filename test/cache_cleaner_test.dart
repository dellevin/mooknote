import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/services/sync/cache_cleaner.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _TestPathProvider extends PathProviderPlatform {
  _TestPathProvider(this.root);

  final Directory root;
  bool aliasTemporaryAndCache = false;

  String get documents => path.join(root.path, 'documents');
  String get temporary =>
      aliasTemporaryAndCache ? cache : path.join(root.path, 'temporary');
  String get cache => path.join(root.path, 'cache');

  @override
  Future<String?> getApplicationDocumentsPath() async => documents;

  @override
  Future<String?> getTemporaryPath() async => temporary;

  @override
  Future<String?> getApplicationCachePath() async => cache;
}

class _ReferencedPathCleaner extends CacheCleaner {
  _ReferencedPathCleaner(this.paths, {super.now});

  final Set<String> paths;

  @override
  Future<Set<String>> getAllDbImagePaths() async => paths;
}

class _MetadataFailingCleaner extends _ReferencedPathCleaner {
  _MetadataFailingCleaner(super.paths, {super.now});

  @override
  Future<int> cleanImageMetadata(
    Set<String> dbImagePaths,
    String appDirPath,
  ) async {
    throw StateError('metadata cleanup failed');
  }
}

class _ImageDeleteFailingCleaner extends _ReferencedPathCleaner {
  _ImageDeleteFailingCleaner(super.paths);

  @override
  Future<void> deleteImageFile(File file) async {
    throw FileSystemException('delete failed', file.path);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late _TestPathProvider paths;
  late PathProviderPlatform originalPathProvider;
  late Database db;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    root = await Directory.systemTemp.createTemp('mooknote-cache-test-');
    paths = _TestPathProvider(root);
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = paths;
    await Directory(paths.documents).create(recursive: true);
    db = await DatabaseHelper.instance.database;
  });

  setUp(() async {
    paths.aliasTemporaryAndCache = false;
    for (final name in [
      'images',
      'temporary',
      'cache',
      'code_cache',
      'app_webview',
    ]) {
      final directory = Directory(path.join(
        name == 'images' ? paths.documents : root.path,
        name,
      ));
      if (await directory.exists()) await directory.delete(recursive: true);
      await directory.create(recursive: true);
    }
    await db.delete('movie_reviews');
    await db.delete('movie_episodes');
    await db.delete('book_chapters');
    await db.delete('game_levels');
    await db.delete('notes');
    await db.delete('image_assets');
    await db.delete('movies');
    await db.delete('sync_tombstones');
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPathProvider;
    await root.delete(recursive: true);
  });

  test('recognizes every fixed temporary-file prefix', () {
    for (final name in [
      'game_poster_1.png',
      'playlist_poster_1.png',
      'journal_poster_1.png',
      'excerpt_share_1.png',
      'mooknote_export_books.xlsx',
    ]) {
      expect(CacheCleaner.isMooknoteTempFile(name), isTrue, reason: name);
    }
    expect(CacheCleaner.isMooknoteTempFile('mooknote_lan_123.zip'), isTrue);
    expect(CacheCleaner.isMooknoteTempFile('unrelated_export.xlsx'), isFalse);
    expect(CacheCleaner.isMooknoteTempDirectory('mooknote_dl_123'), isTrue);
    expect(
        CacheCleaner.isMooknoteTempDirectory('mooknote_restore_123'), isTrue);
    expect(CacheCleaner.isMooknoteTempDirectory('unrelated_download'), isFalse);
  });

  test('stale LAN archives and WebDAV download directories are temporary',
      () async {
    final lanArchive = File(path.join(paths.temporary, 'mooknote_lan_old.zip'));
    await lanArchive.writeAsBytes([1, 2]);

    final staleDownload =
        Directory(path.join(paths.temporary, 'mooknote_dl_old'));
    final stalePart = File(path.join(staleDownload.path, 'part.bin'));
    await stalePart.create(recursive: true);
    await stalePart.writeAsBytes([3, 4, 5]);

    final cleaner = _ReferencedPathCleaner(
      {},
      now: () => DateTime.now().add(const Duration(hours: 2)),
    );
    final scan = await cleaner.analyze();
    final result = await cleaner.clean({CacheCategory.temp});

    expect(scan.temp, 2);
    expect(scan.tempSize, 5);
    expect(result.temp, 2);
    expect(await lanArchive.exists(), isFalse);
    expect(await staleDownload.exists(), isFalse);
  });

  test('scan counts nested files once and excludes persistent WebView data',
      () async {
    final emptyLeaf = Directory(path.join(
      paths.documents,
      'images',
      'empty-parent',
      'empty-child',
    ));
    await emptyLeaf.create(recursive: true);

    final systemFile = File(path.join(paths.cache, 'a', 'b', 'system.bin'));
    await systemFile.create(recursive: true);
    await systemFile.writeAsBytes([1, 2, 3]);
    final exportFile =
        File(path.join(paths.cache, 'mooknote_export_test.xlsx'));
    await exportFile.writeAsBytes([1, 2, 3, 4]);

    final restore =
        Directory(path.join(paths.temporary, 'mooknote_restore_old'));
    final restoreOne = File(path.join(restore.path, 'one.bin'));
    final restoreTwo = File(path.join(restore.path, 'nested', 'two.bin'));
    await restoreOne.create(recursive: true);
    await restoreOne.writeAsBytes([1, 2]);
    await restoreTwo.create(recursive: true);
    await restoreTwo.writeAsBytes([3, 4, 5]);

    final webCache = File(path.join(
      root.path,
      'app_webview',
      'Default',
      'Cache',
      'web.bin',
    ));
    await webCache.create(recursive: true);
    await webCache.writeAsBytes([1, 2, 3, 4, 5]);
    final cookie =
        File(path.join(root.path, 'app_webview', 'Default', 'Cookies'));
    await cookie.writeAsString('session');

    final cleaner = _ReferencedPathCleaner(
      {},
      now: () => DateTime.now().add(const Duration(hours: 2)),
    );
    final progress = <CacheScanProgress>[];
    final scan = await cleaner.analyze(onProgress: progress.add);

    expect(progress.first.phase, CacheScanPhase.databaseReferences);
    expect(progress.last.phase, CacheScanPhase.summary);
    expect(
      progress.map((event) => event.phase).toSet(),
      CacheScanPhase.values.toSet(),
    );
    expect(progress.last.scannedFiles, 5);
    expect(scan.temp, 3);
    expect(scan.tempSize, 9);
    expect(scan.systemCache, 2);
    expect(scan.systemCacheSize, 8);
    expect(scan.emptyDirs, 2);
    expect(scan.isComplete, isTrue);

    final tempResult = await cleaner.clean({CacheCategory.temp});
    expect(tempResult.temp, scan.temp);
    expect(await exportFile.exists(), isFalse);
    expect(await restore.exists(), isFalse);
    expect(await systemFile.exists(), isTrue);
    expect(await webCache.exists(), isTrue);
    expect(await cookie.exists(), isTrue);

    final emptyResult = await cleaner.clean({CacheCategory.emptyDirs});
    expect(emptyResult.emptyDirs, 2);
    expect(await emptyLeaf.exists(), isFalse);
  });

  test('one-hour boundary is included while newer temp files remain', () async {
    final now = DateTime.now();
    final boundary =
        File(path.join(paths.temporary, 'game_poster_boundary.png'));
    final newer = File(path.join(paths.temporary, 'game_poster_newer.png'));
    await boundary.writeAsBytes([1]);
    await newer.writeAsBytes([2]);
    await boundary.setLastModified(now.subtract(const Duration(hours: 1)));
    await newer.setLastModified(
      now.subtract(const Duration(minutes: 59, seconds: 59)),
    );
    final cleaner = _ReferencedPathCleaner({}, now: () => now);

    final scan = await cleaner.analyze();
    expect(scan.temp, 1);

    final result = await cleaner.clean({CacheCategory.temp});
    expect(result.temp, 1);
    expect(await boundary.exists(), isFalse);
    expect(await newer.exists(), isTrue);
  });

  test('orphan cleanup preserves soft-deleted parents and records tombstones',
      () async {
    final now = DateTime.now().toUtc().toIso8601String();
    for (final movie in const [
      ('active-movie', 0),
      ('recycled-movie', 1),
    ]) {
      await db.insert('movies', {
        'id': movie.$1,
        'title': movie.$1,
        'status': 'want_to_watch',
        'category': 'movie',
        'created_at': now,
        'updated_at': now,
        'is_deleted': movie.$2,
      });
    }
    for (final review in const [
      ('valid-review', 'active-movie'),
      ('recycled-review', 'recycled-movie'),
      ('orphan-review', 'missing-movie'),
    ]) {
      await db.insert('movie_reviews', {
        'id': review.$1,
        'movie_id': review.$2,
        'content': review.$1,
        'created_at': now,
        'updated_at': now,
      });
    }

    final scan = await CacheCleaner.instance.analyze();
    expect(scan.orphanData, 1);

    final result =
        await CacheCleaner.instance.clean({CacheCategory.orphanData});
    final remaining = await db.query('movie_reviews', columns: ['id']);
    final tombstones = await db.query(
      'sync_tombstones',
      where: 'entity_type = ? AND entity_id = ?',
      whereArgs: ['movie_reviews', 'orphan-review'],
    );

    expect(result.orphanData, 1);
    expect(result.total, 1);
    expect(
      remaining.map((row) => row['id']),
      unorderedEquals(['valid-review', 'recycled-review']),
    );
    expect(tombstones, hasLength(1));
  });

  test('failed deletions are described as partial completion', () {
    const result = CacheCleanResult(
      images: 0,
      temp: 1,
      systemCache: 0,
      emptyDirs: 0,
      failed: 1,
    );

    expect(result.partiallyCompleted, isTrue);
    expect(result.description, startsWith('部分完成'));
    expect(result.description, contains('1 项失败'));
  });

  test('relative referenced paths use app directory and Windows ignores case',
      () async {
    final referenced = File(path.join(
      paths.documents,
      'images',
      'Books',
      'REF.JPG',
    ));
    await referenced.create(recursive: true);
    await referenced.writeAsBytes([1]);
    final orphan = File(path.join(paths.documents, 'images', 'orphan.jpg'));
    await orphan.writeAsBytes([2]);

    final cleaner = _ReferencedPathCleaner({'images/Books/ref.jpg'});
    final scan = await cleaner.analyze();

    expect(scan.images, Platform.isWindows ? 1 : 2);
  });

  test('soft-deleted chapter attachments stay protected', () async {
    final attachment = File(path.join(
      paths.documents,
      'images',
      'books',
      'book-1',
      'chapters',
      'chapter-1',
      'attachment.jpg',
    ));
    await attachment.create(recursive: true);
    await attachment.writeAsBytes([1]);
    final now = DateTime.now().toIso8601String();
    await db.insert('book_chapters', {
      'id': 'chapter-1',
      'book_id': 'book-1',
      'chapter_no': 1,
      'images': jsonEncode([attachment.path]),
      'is_deleted': 1,
      'created_at': now,
      'updated_at': now,
    });

    final scan = await CacheCleaner.instance.analyze();
    expect(scan.images, 0);

    final result = await CacheCleaner.instance.clean({CacheCategory.images});
    expect(result.images, 0);
    expect(result.protected, 1);
    expect(await attachment.exists(), isTrue);
  });

  test('image cleanup reports deleted metadata and leaves selected categories',
      () async {
    final orphan = File(path.join(paths.documents, 'images', 'orphan.jpg'));
    await orphan.writeAsBytes([1]);
    final unrelatedTemp =
        File(path.join(paths.temporary, 'game_poster_old.png'));
    await unrelatedTemp.writeAsBytes([1]);
    await unrelatedTemp
        .setLastModified(DateTime.now().subtract(const Duration(hours: 2)));
    final now = DateTime.now().toIso8601String();
    await db.insert('image_assets', {
      'id': 'orphan-metadata',
      'path': 'orphan.jpg',
      'title': 'Old title',
      'created_at': now,
      'updated_at': now,
    });

    final result = await CacheCleaner.instance.clean({CacheCategory.images});

    expect(result.images, 1);
    expect(result.metadataRemoved, 1);
    expect(await orphan.exists(), isFalse);
    expect(await unrelatedTemp.exists(), isTrue);
  });

  test('restore cleanup accounts for nested files without recursive deletion',
      () async {
    final restore =
        Directory(path.join(paths.temporary, 'mooknote_restore_nested'));
    final first = File(path.join(restore.path, 'first.bin'));
    final second = File(path.join(restore.path, 'deep', 'second.bin'));
    await first.create(recursive: true);
    await first.writeAsBytes([1]);
    await second.create(recursive: true);
    await second.writeAsBytes([2, 3]);
    final cleaner = _ReferencedPathCleaner(
      {},
      now: () => DateTime.now().add(const Duration(hours: 2)),
    );

    final scan = await cleaner.analyze();
    final result = await cleaner.clean({CacheCategory.temp});

    expect(scan.temp, 2);
    expect(scan.tempSize, 3);
    expect(result.temp, 2);
    expect(result.failed, 0);
    expect(await restore.exists(), isFalse);
  });

  test('metadata is retained when no corresponding image was deleted',
      () async {
    final referenced = File(path.join(
      paths.documents,
      'images',
      'Books',
      'REF.JPG',
    ));
    await referenced.create(recursive: true);
    await referenced.writeAsBytes([1]);
    final now = DateTime.now().toIso8601String();
    await db.insert('image_assets', {
      'id': 'referenced-metadata',
      'path': 'Books/REF.JPG',
      'title': 'Keep title',
      'created_at': now,
      'updated_at': now,
    });
    await db.insert('image_assets', {
      'id': 'orphan-metadata',
      'path': 'Books/missing.jpg',
      'title': 'Remove title',
      'created_at': now,
      'updated_at': now,
    });
    final dbPath =
        Platform.isWindows ? 'images/Books/ref.jpg' : 'images/Books/REF.JPG';
    final cleaner = _ReferencedPathCleaner({dbPath});

    final result = await cleaner.clean({CacheCategory.images});
    final rows = await db.query('image_assets', columns: ['id']);

    expect(result.images, 0);
    expect(result.metadataRemoved, 0);
    expect(
      rows.map((row) => row['id']),
      unorderedEquals(['referenced-metadata', 'orphan-metadata']),
    );
    expect(await referenced.exists(), isTrue);
  });

  test('metadata failure is partial and later cleanup categories continue',
      () async {
    final orphan = File(path.join(paths.documents, 'images', 'orphan.jpg'));
    await orphan.writeAsBytes([1]);
    final emptyDir =
        Directory(path.join(paths.documents, 'images', 'empty-child'));
    await emptyDir.create(recursive: true);
    final temp = File(path.join(paths.temporary, 'game_poster_old.png'));
    await temp.writeAsBytes([2]);
    final cache = File(path.join(paths.cache, 'system.bin'));
    await cache.writeAsBytes([3]);
    final cleaner = _MetadataFailingCleaner(
      {},
      now: () => DateTime.now().add(const Duration(hours: 2)),
    );

    final result = await cleaner.clean(CacheCategory.values.toSet());

    expect(result.images, 1);
    expect(result.temp, 1);
    expect(result.systemCache, 1);
    expect(result.emptyDirs, greaterThanOrEqualTo(1));
    expect(result.failed, 1);
    expect(result.partiallyCompleted, isTrue);
    expect(await orphan.exists(), isFalse);
    expect(await temp.exists(), isFalse);
    expect(await cache.exists(), isFalse);
    expect(await emptyDir.exists(), isFalse);
  });

  test('stale empty restore directories are selectable cleanup items',
      () async {
    final restore =
        Directory(path.join(paths.temporary, 'mooknote_restore_empty'));
    await restore.create(recursive: true);
    final cleaner = _ReferencedPathCleaner(
      {},
      now: () => DateTime.now().add(const Duration(hours: 2)),
    );

    final scan = await cleaner.analyze();
    final result = await cleaner.clean({CacheCategory.temp});

    expect(scan.temp, 1);
    expect(scan.tempSize, 0);
    expect(result.temp, 1);
    expect(result.failed, 0);
    expect(await restore.exists(), isFalse);
  });

  test('aliased temp and cache roots are classified and deleted once',
      () async {
    paths.aliasTemporaryAndCache = true;
    final now = DateTime.now().add(const Duration(hours: 2));
    final stale = File(path.join(paths.cache, 'game_poster_stale.png'));
    final fresh =
        File(path.join(paths.cache, 'nested', 'game_poster_fresh.png'));
    final system = File(path.join(paths.cache, 'nested', 'system.bin'));
    final restore = File(path.join(
      paths.cache,
      'mooknote_restore_old',
      'restored.bin',
    ));
    for (final file in [stale, fresh, system, restore]) {
      await file.create(recursive: true);
      await file.writeAsBytes([1]);
    }
    await stale.setLastModified(now.subtract(const Duration(hours: 2)));
    await fresh.setLastModified(now.subtract(const Duration(minutes: 10)));
    final cleaner = _ReferencedPathCleaner({}, now: () => now);

    final scan = await cleaner.analyze();
    expect(scan.temp, 2);
    expect(scan.systemCache, 1);

    final tempResult = await cleaner.clean({CacheCategory.temp});
    expect(tempResult.temp, 2);
    expect(await stale.exists(), isFalse);
    expect(await restore.exists(), isFalse);
    expect(await fresh.exists(), isTrue);
    expect(await system.exists(), isTrue);

    final systemResult = await cleaner.clean({CacheCategory.systemCache});
    expect(systemResult.systemCache, 1);
    expect(await fresh.exists(), isTrue);
    expect(await system.exists(), isFalse);
  });

  test('fresh recognized cache-root temp files survive every category',
      () async {
    final now = DateTime.now();
    final fresh = File(path.join(
      paths.cache,
      'nested',
      'playlist_poster_fresh.png',
    ));
    await fresh.create(recursive: true);
    await fresh.writeAsBytes([1]);
    await fresh.setLastModified(now.subtract(const Duration(minutes: 30)));
    final cleaner = _ReferencedPathCleaner({}, now: () => now);

    final scan = await cleaner.analyze();
    final result = await cleaner.clean({
      CacheCategory.temp,
      CacheCategory.systemCache,
    });

    expect(scan.temp, 0);
    expect(scan.systemCache, 0);
    expect(result.temp, 0);
    expect(result.systemCache, 0);
    expect(await fresh.exists(), isTrue);
  });

  test('malformed image-path JSON marks scan unsafe and blocks image cleanup',
      () async {
    final orphan = File(path.join(paths.documents, 'images', 'orphan.jpg'));
    await orphan.writeAsBytes([1]);
    final now = DateTime.now().toIso8601String();
    await db.insert('notes', {
      'id': 'malformed-note',
      'title': '',
      'content': '',
      'content_type': 'markdown',
      'images': '{bad json',
      'created_at': now,
      'updated_at': now,
    });

    final progress = <CacheScanProgress>[];
    final scan = await CacheCleaner.instance.analyze(
      onProgress: progress.add,
    );
    expect(scan.isComplete, isFalse);
    expect(scan.images, 0);
    expect(progress.last.phase, CacheScanPhase.summary);

    final result = await CacheCleaner.instance.clean({CacheCategory.images});
    expect(result.images, 0);
    expect(result.failed, 1);
    expect(await orphan.exists(), isTrue);
  });

  test('confirmation estimate matches cleanup when selected files empty dirs',
      () async {
    final now = DateTime.now();
    final stale = File(path.join(
      paths.cache,
      'parent',
      'child',
      'excerpt_share_old.png',
    ));
    await stale.create(recursive: true);
    await stale.writeAsBytes([1]);
    await stale.setLastModified(now.subtract(const Duration(hours: 2)));
    final cleaner = _ReferencedPathCleaner({}, now: () => now);
    final categories = {CacheCategory.temp, CacheCategory.emptyDirs};

    final scan = await cleaner.analyze();
    final estimated = scan.countForCategories(categories);
    final result = await cleaner.clean(categories);

    expect(estimated, 3);
    expect(result.total, estimated);
    expect(result.temp, 1);
    expect(result.emptyDirs, 2);
  });

  test('failed image deletion retains its image_assets metadata', () async {
    final orphan = File(path.join(paths.documents, 'images', 'orphan.jpg'));
    await orphan.writeAsBytes([1]);
    final now = DateTime.now().toIso8601String();
    await db.insert('image_assets', {
      'id': 'failed-delete-metadata',
      'path': 'orphan.jpg',
      'title': 'Keep title',
      'created_at': now,
      'updated_at': now,
    });
    final cleaner = _ImageDeleteFailingCleaner({});

    final result = await cleaner.clean({CacheCategory.images});
    final metadata = await db.query(
      'image_assets',
      where: 'id = ?',
      whereArgs: ['failed-delete-metadata'],
    );

    expect(result.images, 0);
    expect(result.failed, 1);
    expect(result.metadataRemoved, 0);
    expect(metadata, hasLength(1));
    expect(await orphan.exists(), isTrue);
  });
}
