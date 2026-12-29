import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/services/sync/incremental/inc_protocol.dart';
import 'package:mooknote/services/sync/incremental/inc_remote_store.dart';
import 'package:mooknote/services/sync/incremental/inc_sync_service.dart';
import 'package:mooknote/services/sync/incremental/sync_meta_store.dart';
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

class _MemoryRemote implements IncRemoteStore {
  Manifest? manifest = Manifest(
    version: 1,
    createdAt: '2026-01-01T00:00:00Z',
    clientId: 'snapshot-client',
    foldedDeltas: [],
    chunks: {},
    images: {},
    tombstones: [],
  );
  final blobs = <String, Uint8List>{};
  final deltas = <String, DeltaFile?>{};
  final uploads = <DeltaFile>[];
  bool failUpload = false;

  @override
  Future<Manifest?> getManifest() async => manifest;
  @override
  Future<bool> putManifest(Manifest value) async {
    manifest = value;
    return true;
  }

  @override
  Future<List<String>?> listDeltaNames() async => deltas.keys.toList();
  @override
  Future<DeltaFile?> getDelta(String name) async => deltas[name];
  @override
  Future<bool> putDelta(String name, DeltaFile delta) async {
    if (failUpload) return false;
    uploads.add(delta);
    deltas[name] = delta;
    return true;
  }

  @override
  Future<bool> blobExists(String hash) async => blobs.containsKey(hash);
  @override
  Future<Uint8List?> getBlob(String hash) async => blobs[hash];
  @override
  Future<bool> putBlob(String hash, Uint8List bytes) async {
    blobs[hash] = bytes;
    return true;
  }

  @override
  Future<bool> uploadBlob(String hash, Uint8List bytes) => putBlob(hash, bytes);
  @override
  Future<void> deleteDelta(String name) async {
    deltas.remove(name);
  }

  @override
  void close() {}
}

const _old = '2026-02-01T00:00:00Z';
const _new = '2026-06-01T00:00:00Z';

Movie _movie(String title, String ts, {String id = 'movie'}) => Movie(
      id: id,
      title: title,
      status: 'watched',
      createdAt: DateTime.utc(2024),
      updatedAt: DateTime.parse(ts),
    );

DeltaOp _upsert(String title, String ts) => DeltaOp(
      table: 'movies',
      id: 'movie',
      ts: ts,
      deleted: false,
      row: _movie(title, ts).toJson(),
    );

DeltaOp _delete(String ts) =>
    DeltaOp(table: 'movies', id: 'movie', ts: ts, deleted: true);

DeltaFile _delta(List<DeltaOp> ops, {String client = 'remote-client'}) =>
    DeltaFile(
      clientId: client,
      // 包创建时间与记录修改时间不同，恢复必须按每条 op 的 ts 合并。
      createdAt: '2026-12-01T00:00:00Z',
      ops: ops, images: {},
    );

DeltaOp _groupUpdate(String title, String ts) => DeltaOp(
      table: 'movies',
      id: 'movie',
      ts: ts,
      deleted: false,
      groups: {
        'movie_episodes': [
          MovieEpisode(
            id: 'episode',
            movieId: 'movie',
            episodeNo: 1,
            title: title,
            createdAt: DateTime.utc(2024),
            updatedAt: DateTime.parse(ts),
          ).toJson(),
        ],
      },
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = 'sync-regression';
  final meta = SyncMetaStore.forChannel(channel);
  late Directory tempDir;
  late PathProviderPlatform originalPathProvider;
  late _MemoryRemote remote;
  late IncSyncService service;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('inc-sync-service-test-');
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
    for (final table in [
      'movie_episodes',
      'movies',
      'sync_meta',
      'sync_tombstones',
      'sync_tombstone_state'
    ]) {
      await db.delete(table);
    }
    remote = _MemoryRemote();
    service = IncSyncService.custom(
      channel: channel,
      remoteFactory: () async => remote,
    );
  });

  Future<List<Map<String, Object?>>> movies() async {
    final db = await DatabaseHelper.instance.database;
    return db.query('movies');
  }

  Future<void> insertLocal() async {
    final db = await DatabaseHelper.instance.database;
    await db.insert('movies', _movie('Local only', _old, id: 'local').toJson());
  }

  Future<void> expectLocalUploaded() async {
    final result = await service.upload();
    expect(result.success, isTrue, reason: result.message);
    expect(remote.uploads.expand((delta) => delta.ops).map((op) => op.id),
        contains('local'));
  }

  void snapshot(String title, String ts) {
    remote.manifest!.chunks['movies'] = [
      const ChunkIndex(hash: 'movie-chunk', ids: ['movie']),
    ];
    remote.blobs['movie-chunk'] = Uint8List.fromList(utf8.encode(jsonEncode({
      'rows': [_movie(title, ts).toJson()],
    })));
  }

  test('first upload includes pre-existing local-only records', () async {
    await insertLocal();
    await expectLocalUploaded();
    expect(await meta.get(SyncMetaStore.pushAfter), isNotNull);
  });

  test('first download does not mark local-only records as uploaded', () async {
    await insertLocal();
    expect((await service.download()).success, isTrue);
    expect(await meta.get(SyncMetaStore.pushAfter), isNull);
    await expectLocalUploaded();
  });

  test('first restore leaves local-only records pending upload', () async {
    await insertLocal();
    expect((await service.restoreDownload()).success, isTrue);
    await expectLocalUploaded();
  });

  test('failed first upload keeps local records pending for retry', () async {
    await insertLocal();
    remote.failUpload = true;
    expect((await service.upload()).success, isFalse);
    expect(await meta.get(SyncMetaStore.pushAfter), isNull);
    remote.failUpload = false;
    await expectLocalUploaded();
  });

  for (final newestFirst in [true, false]) {
    test('restore keeps latest delta with newestFirst=$newestFirst', () async {
      final entries = [
        MapEntry('new.json', _delta([_upsert('New', _new)])),
        MapEntry('old.json', _delta([_upsert('Old', _old)])),
      ];
      remote.deltas.addEntries(newestFirst ? entries : entries.reversed);
      expect((await service.restoreDownload()).success, isTrue);
      expect((await movies()).single['title'], 'New');
    });
  }

  test('restore orders individual operations inside one delta', () async {
    remote.deltas['mixed.json'] =
        _delta([_upsert('New', _new), _upsert('Old', _old)]);
    expect((await service.restoreDownload()).success, isTrue);
    expect((await movies()).single['title'], 'New');
  });

  test('restore timestamp ties use remote client ID, not file order', () async {
    remote.deltas['first.json'] =
        _delta([_upsert('Winner', _new)], client: 'z');
    remote.deltas['last.json'] = _delta([_upsert('Loser', _new)], client: 'a');
    expect((await service.restoreDownload()).success, isTrue);
    expect((await movies()).single['title'], 'Winner');
  });

  test('restore still overwrites a newer local version with cloud data',
      () async {
    final db = await DatabaseHelper.instance.database;
    await db.insert(
        'movies', _movie('Local newer', '2027-01-01T00:00:00Z').toJson());
    remote.deltas['old.json'] = _delta([_upsert('Cloud', _old)]);
    expect((await service.restoreDownload()).success, isTrue);
    expect((await movies()).single['title'], 'Cloud');
  });

  test('old delta does not overwrite a newer manifest row', () async {
    snapshot('Snapshot newer', _new);
    remote.deltas['old.json'] = _delta([_upsert('Old delta', _old)]);
    expect((await service.restoreDownload()).success, isTrue);
    expect((await movies()).single['title'], 'Snapshot newer');
  });

  test('restore does not resurrect a newer deletion with an old delta',
      () async {
    remote.deltas['delete.json'] = _delta([_delete(_new)]);
    remote.deltas['old.json'] = _delta([_upsert('Old', _old)]);
    expect((await service.restoreDownload()).success, isTrue);
    expect(await movies(), isEmpty);
  });

  test('restore does not apply an old deletion after a newer upsert', () async {
    remote.deltas['new.json'] = _delta([_upsert('New', _new)]);
    remote.deltas['delete.json'] = _delta([_delete(_old)]);
    expect((await service.restoreDownload()).success, isTrue);
    expect((await movies()).single['title'], 'New');
  });

  test('manifest tombstone prevents resurrection by an old delta', () async {
    remote.manifest!.tombstones.add(const TombstoneEntry(
      table: 'movies',
      id: 'movie',
      ts: _new,
      clientId: 'remote-client',
    ));
    remote.deltas['old.json'] = _delta([_upsert('Old', _old)]);
    expect((await service.restoreDownload()).success, isTrue);
    expect(await movies(), isEmpty);
  });

  test('missing chunk fails without advancing last success or push state',
      () async {
    await insertLocal();
    snapshot('Remote', _new);
    remote.blobs.clear();
    final result = await service.upload();
    expect(result.success, isFalse);
    expect(result.message, contains('重试'));
    expect(await meta.getInt(SyncMetaStore.manifestVersion), 0);
    expect(await meta.get(SyncMetaStore.lastSync), isNull);
    expect(await meta.get(SyncMetaStore.pushAfter), isNull);
    expect(remote.uploads, isEmpty);

    snapshot('Remote', _new);
    await expectLocalUploaded();
    expect((await movies()).map((row) => row['id']),
        containsAll(['movie', 'local']));
  });

  test('missing delta fails sync and can be retried', () async {
    remote.deltas['missing.json'] = null;
    final result = await service.download();
    expect(result.success, isFalse);
    expect(await meta.getAppliedDeltas(), isEmpty);
    expect(await meta.get(SyncMetaStore.lastSync), isNull);

    remote.deltas['missing.json'] = _delta([_upsert('Retry', _new)]);
    expect((await service.download()).success, isTrue);
    expect((await movies()).single['title'], 'Retry');
    expect(await meta.getAppliedDeltas(), contains('missing.json'));
  });

  test('partial download reports failure and retains successful progress',
      () async {
    snapshot('Downloaded', _new);
    remote.deltas['missing.json'] = null;
    final result = await service.download();
    expect(result.success, isFalse);
    expect(result.needReload, isTrue);
    expect(result.downloadedRecords, 1);
    expect(await meta.getSeenChunks(), contains('movie-chunk'));
    expect((await movies()).single['title'], 'Downloaded');
  });

  test('missing image fails sync and retries the incomplete chunk', () async {
    remote.manifest!.chunks['movies'] = [
      const ChunkIndex(hash: 'image-chunk', ids: ['movie']),
    ];
    final row = _movie('With poster', _new).toJson();
    row['poster_path'] = '/remote/images/movies/movie/poster.jpg';
    remote.blobs['image-chunk'] = Uint8List.fromList(utf8.encode(jsonEncode({
      'rows': [row]
    })));
    remote.manifest!.images['movies/movie/poster.jpg'] = 'poster-blob';
    expect((await service.download()).success, isFalse);
    expect(await meta.getSeenChunks(), isEmpty);
    remote.blobs['poster-blob'] = Uint8List.fromList([1, 2, 3]);
    final retry = await service.download();
    expect(retry.success, isTrue);
    expect(retry.downloadedImages, 1);
    expect(await meta.getSeenChunks(), contains('image-chunk'));
  });

  test('restore keeps newest group-only update regardless of file order',
      () async {
    snapshot('Parent', _old);
    remote.deltas['new-group.json'] =
        _delta([_groupUpdate('New episode', _new)]);
    remote.deltas['old-group.json'] =
        _delta([_groupUpdate('Old episode', '2026-04-01T00:00:00Z')]);
    expect((await service.restoreDownload()).success, isTrue);
    final db = await DatabaseHelper.instance.database;
    expect((await db.query('movie_episodes')).single['title'], 'New episode');
  });

  test('restore keeps newer groups when an older parent op arrives later',
      () async {
    snapshot('Parent', _old);
    final olderParent = _upsert('Updated parent', '2026-04-01T00:00:00Z');
    remote.deltas['mixed.json'] = _delta([
      _groupUpdate('New episode', _new),
      DeltaOp(
          table: olderParent.table,
          id: olderParent.id,
          ts: olderParent.ts,
          deleted: false,
          row: olderParent.row,
          groups: _groupUpdate('Old episode', olderParent.ts).groups),
    ]);
    expect((await service.restoreDownload()).success, isTrue);
    final db = await DatabaseHelper.instance.database;
    expect((await movies()).single['title'], 'Updated parent');
    expect((await db.query('movie_episodes')).single['title'], 'New episode');
  });

  test('restore compares timestamps as instants across time zones', () async {
    remote.deltas['new.json'] =
        _delta([_upsert('Later UTC', '2026-06-01T01:00:00Z')]);
    remote.deltas['old.json'] =
        _delta([_upsert('Earlier UTC', '2026-06-01T08:00:00+08:00')]);
    expect((await service.restoreDownload()).success, isTrue);
    expect((await movies()).single['title'], 'Later UTC');
  });

  test('successful upload does not repeat unchanged local records', () async {
    await insertLocal();
    await expectLocalUploaded();
    final count = remote.uploads.length;
    expect((await service.upload()).success, isTrue);
    expect(remote.uploads, hasLength(count));
  });

  test('download preserves an existing upload watermark', () async {
    await meta.set(SyncMetaStore.pushAfter, _old);
    expect((await service.download()).success, isTrue);
    expect(await meta.get(SyncMetaStore.pushAfter), _old);
  });

  test('empty complete remote still succeeds', () async {
    expect((await service.download()).success, isTrue);
    expect(await meta.get(SyncMetaStore.lastSync), isNotNull);
  });

  test('new remote still creates a baseline containing local records',
      () async {
    await insertLocal();
    remote.manifest = null;
    final result = await service.upload();
    expect(result.success, isTrue);
    expect(remote.manifest!.chunks['movies']!.expand((chunk) => chunk.ids),
        contains('local'));
    expect(await meta.get(SyncMetaStore.pushAfter), isNotNull);
  });

  test('invalid chunk fails sync and remains retryable', () async {
    snapshot('Remote', _new);
    remote.blobs['movie-chunk'] =
        Uint8List.fromList(utf8.encode('invalid JSON'));
    expect((await service.download()).success, isFalse);
    expect(await meta.getSeenChunks(), isEmpty);
    expect(await meta.get(SyncMetaStore.lastSync), isNull);
    snapshot('Remote', _new);
    expect((await service.download()).success, isTrue);
    expect((await movies()).single['title'], 'Remote');
  });
}
