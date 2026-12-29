import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/services/sync/incremental/sync_meta_store.dart';
import 'package:mooknote/services/sync/incremental/sync_tombstones.dart';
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
    tempDir = await Directory.systemTemp.createTemp('sync-channel-test-');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(tempDir.path);
    await DatabaseHelper.instance.database;
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPathProvider;
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    final db = await DatabaseHelper.instance.database;
    await db.delete('sync_tombstone_state');
    await db.delete('sync_tombstones');
    await db.delete('sync_meta');
  });

  test('sync metadata namespaces are independent per channel', () async {
    const webdav = SyncMetaStore.legacy();
    final s3 = SyncMetaStore.forChannel('s3:bucket-a');
    final otherBucket = SyncMetaStore.forChannel('s3:bucket-b');

    await webdav.set(SyncMetaStore.pushAfter, 'webdav-time');
    await s3.set(SyncMetaStore.pushAfter, 's3-time');
    await s3.set(SyncMetaStore.manifestVersion, '7');

    expect(await webdav.get(SyncMetaStore.pushAfter), 'webdav-time');
    expect(await s3.get(SyncMetaStore.pushAfter), 's3-time');
    expect(await otherBucket.get(SyncMetaStore.pushAfter), isNull);
    expect(await s3.getInt(SyncMetaStore.manifestVersion), 7);

    await SyncMetaStore.clearPushAfterAfterRestore();
    expect(await webdav.get(SyncMetaStore.pushAfter), isNull);
    expect(await s3.get(SyncMetaStore.pushAfter), isNull);
    expect(await s3.get(SyncMetaStore.manifestVersion), '7');
  });

  test('tombstone push and compaction state is isolated by channel', () async {
    await SyncTombstones.recordRemote(
        'movies', 'movie-1', '2026-01-01T00:00:00Z', 'device');

    final webdavRows = await SyncTombstones.takePending('webdav');
    final s3Rows = await SyncTombstones.takePending('s3:bucket-a');
    expect(webdavRows, hasLength(1));
    expect(s3Rows, hasLength(1));

    await SyncTombstones.markPushed('webdav', webdavRows);
    expect(await SyncTombstones.takePending('webdav'), isEmpty);
    expect(await SyncTombstones.takePending('s3:bucket-a'), hasLength(1));

    await SyncTombstones.clearEmbedded('webdav', webdavRows);
    expect(await SyncTombstones.all('webdav'), isEmpty);
    expect(await SyncTombstones.all('s3:bucket-a'), hasLength(1));

    await SyncTombstones.markPushed('s3:bucket-a', s3Rows);
    await SyncTombstones.clearEmbedded('s3:bucket-a', s3Rows);
    expect(await SyncTombstones.all('s3:bucket-a'), isEmpty);

    await SyncTombstones.recordRemote(
        'movies', 'movie-1', '2026-01-02T00:00:00Z', 'device');
    expect(await SyncTombstones.takePending('webdav'), hasLength(1));
    expect(await SyncTombstones.takePending('s3:bucket-a'), hasLength(1));
  });
}
