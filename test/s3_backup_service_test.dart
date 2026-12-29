import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:minio/minio.dart';
import 'package:minio/models.dart';
import 'package:minio/src/minio_client.dart' show MinioResponse;
import 'package:mooknote/services/sync/s3_backup_service.dart';
import 'package:mooknote/services/sync/s3_config_store.dart';
import 'package:path/path.dart' as p;

void main() {
  const config = S3Config(
    endpoint: 'https://s3.example.com',
    bucket: 'backups',
    region: 'us-east-1',
    accessKey: 'a',
    secretKey: 's',
    prefix: 'mooknote/backups/',
  );

  test('new keys are unique, timestamped and constrained to backup prefix', () {
    final first = S3BackupService.newBackupKey(config);
    final second = S3BackupService.newBackupKey(config);
    expect(first, startsWith('mooknote/backups/backup_'));
    expect(first, endsWith('.zip'));
    expect(first, isNot(second));
    expect(S3BackupService.isBackupKey(config, first), isTrue);
    expect(
        S3BackupService.isBackupKey(
            config, '${config.normalizedPrefix}other.zip'),
        isFalse);
    expect(
        S3BackupService.isBackupKey(config,
            'other/backup_20260101T000000000000Z_00000000-0000-4000-8000-000000000000.zip'),
        isFalse);
    expect(
        S3BackupService.isBackupKey(config,
            '${config.normalizedPrefix}subdir/backup_20260101T000000000000Z_00000000-0000-4000-8000-000000000000.zip'),
        isFalse);
  });

  test('backup timestamps have fixed-width date, time and microseconds', () {
    expect(
      S3BackupService.backupFileName(DateTime.utc(2026, 1, 2, 3, 4, 5, 6, 7),
          '00000000-0000-4000-8000-000000000000'),
      'backup_20260102T030405006007Z_00000000-0000-4000-8000-000000000000.zip',
    );
  });

  test('errors are mapped without raw server response or credentials', () {
    const secret = 'very-secret';
    final error = S3BackupService.describeError(Exception(secret));
    expect(error.message, isNot(contains(secret)));
    expect(S3BackupService.describeError(const SocketException('host')).message,
        contains('网络'));
    expect(
        S3BackupService.describeError(const S3BackupException('safe')).message,
        'safe');
  });

  test('404 response without parsed S3 code is treated as missing', () {
    final response = MinioResponse.bytes(Uint8List(0), 404);
    final mapped = S3BackupService.describeError(MinioS3Error(
        'Not Found', Error('Not Found', null, 'Not Found', null), response));
    expect(mapped.notFound, isTrue);
  });

  test('missing incremental object is absent without fetching its ACL',
      () async {
    final client = _FakeMinio();
    final service = S3BackupService(clientFactory: (_) => client);
    expect(await service.incObjectExists(config, 'blobs/abc'), isFalse);
    expect(client.statCalls, 1);
    expect(client.retrieveAcls, isFalse);
  });

  test('forbidden HEAD falls back to exact-prefix LIST for object existence',
      () async {
    final client = _FakeMinio()..headForbidden = true;
    final service = S3BackupService(clientFactory: (_) => client);
    final key = '${config.normalizedPrefix}inc2/blobs/abc';
    client.pages.add(_page([_object(key, 1)]));

    expect(await service.incObjectExists(config, 'blobs/abc'), isTrue);
    expect(client.statCalls, 1);
    expect(client.prefixes.single, key);

    client.pages.add(_page([]));
    expect(await service.incObjectExists(config, 'blobs/def'), isFalse);
    expect(client.statCalls, 1, reason: '后续应直接复用 LIST 模式');
  });

  test('list follows continuation tokens and excludes unrelated objects',
      () async {
    final client = _FakeMinio();
    final service = S3BackupService(clientFactory: (_) => client);
    client.pages.add(_page([
      _object('${config.normalizedPrefix}other.zip', 1),
      _object('${config.normalizedPrefix}inc2/manifest.json', 100),
      _object('other/${S3BackupService.newBackupKey(config)}', 100),
      _object(S3BackupService.newBackupKey(config), 12),
    ], truncated: true, token: 'next'));
    client.pages
        .add(_page([_object(S3BackupService.newBackupKey(config), 34)]));

    final entries = await service.listBackups(config);
    expect(entries, hasLength(2));
    expect(client.tokens, [null, 'next']);
    expect(entries.map((entry) => entry.size), containsAll([12, 34]));
  });

  S3BackupEntry backupAt(int day) => S3BackupEntry(
      key:
          '${config.normalizedPrefix}${S3BackupService.backupFileName(DateTime.utc(2026, 1, day), '00000000-0000-4000-8000-000000000000')}',
      size: 100,
      modified: DateTime.utc(2026, 1, day));

  test('successful upload keeps five and deletes excess backups oldest first',
      () async {
    final entries = List.generate(8, (i) => backupAt(i + 1));
    final service = _RetentionService(entries.reversed.toList());
    final newest = entries.last;
    final result =
        await service.uploadAndPrune(config, File('unused'), newest.key);
    expect(service.events.first, 'upload');
    expect(service.events[1], 'list');
    expect(service.deleted, entries.take(3).map((entry) => entry.key));
    expect(result.backups!.map((entry) => entry.key),
        entries.reversed.take(5).map((entry) => entry.key));
    expect(result.cleanupWarning, isNull);
  });

  test('five or fewer backups do not cause deletions', () async {
    for (final count in [1, 4, 5]) {
      final entries = List.generate(count, (i) => backupAt(i + 1));
      final service = _RetentionService(entries);
      final result = await service.uploadAndPrune(
          config, File('unused'), entries.last.key);
      expect(service.deleted, isEmpty);
      expect(result.backups, hasLength(count));
      expect(result.cleanupWarning, isNull);
    }
  });

  test('failed upload never lists or deletes old backups', () async {
    final service = _RetentionService(List.generate(6, (i) => backupAt(i + 1)))
      ..failUpload = true;
    await expectLater(
        service.uploadAndPrune(config, File('unused'), backupAt(6).key),
        throwsA(isA<S3BackupException>()));
    expect(service.events, ['upload']);
    expect(service.deleted, isEmpty);
  });

  test('cleanup failures report uploaded backup separately', () async {
    for (final failList in [true, false]) {
      final service =
          _RetentionService(List.generate(7, (i) => backupAt(i + 1)))
            ..failList = failList
            ..failDelete = !failList;
      final result =
          await service.uploadAndPrune(config, File('unused'), backupAt(7).key);
      expect(result.backups, isNull);
      expect(result.cleanupWarning, contains('新备份已上传'));
      expect(service.deleted, isEmpty);
      expect(service.events.first, 'upload');
    }
  });

  test('partial cleanup stops at failure and never deletes the new backup',
      () async {
    final entries = List.generate(8, (i) => backupAt(i + 1));
    final service = _RetentionService(entries)..failDeleteAfter = 1;
    final result =
        await service.uploadAndPrune(config, File('unused'), entries.last.key);
    expect(service.deleted, [entries.first.key]);
    expect(service.events, ['upload', 'list', 'delete', 'delete']);
    expect(result.cleanupWarning, isNotNull);
    expect(service.deleted, isNot(contains(entries.last.key)));
  });

  test('missing uploaded file in listing prevents any pruning', () async {
    final service = _RetentionService(List.generate(7, (i) => backupAt(i + 1)));
    final result =
        await service.uploadAndPrune(config, File('unused'), backupAt(8).key);
    expect(result.cleanupWarning, isNotNull);
    expect(service.deleted, isEmpty);
  });

  test('uploaded file is protected even if its timestamp appears older',
      () async {
    final entries = List.generate(7, (i) => backupAt(i + 1));
    final service = _RetentionService(entries);
    final result =
        await service.uploadAndPrune(config, File('unused'), entries.first.key);
    expect(
        result.backups!.map((entry) => entry.key), contains(entries.first.key));
    expect(service.deleted, [entries[1].key, entries[2].key]);
    expect(result.backups, hasLength(5));
  });

  test('download streams exact bytes and removes incomplete target on mismatch',
      () async {
    final client = _FakeMinio();
    final service = S3BackupService(clientFactory: (_) => client);
    final bytes = Uint8List.fromList(List.generate(1024, (i) => i % 256));
    client.data = bytes;
    final directory = await Directory.systemTemp.createTemp('s3_download_test');
    try {
      final target = File(p.join(directory.path, 'backup.zip'));
      final entry = S3BackupEntry(
          key: S3BackupService.newBackupKey(config),
          size: bytes.length,
          modified: DateTime.utc(2026));
      var lastProgress = 0;
      await service.download(config, entry, target, onProgress: (sent, total) {
        lastProgress = sent;
        expect(total, bytes.length);
      });
      expect(await target.readAsBytes(), bytes);
      expect(lastProgress, bytes.length);

      client.data = bytes.sublist(0, 10);
      await target.delete();
      await expectLater(service.download(config, entry, target),
          throwsA(isA<S3BackupException>()));
      expect(await target.exists(), isFalse);
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('backup credential filters include all known token preference keys', () {
    final source =
        File('lib/services/sync/backup_service.dart').readAsStringSync();
    final start =
        source.indexOf('static const Set<String> _credentialPrefsKeys');
    final end = source.indexOf('};', start);
    final keys = source.substring(start, end);
    for (final key in [
      'webdav_config',
      'movieSearchToken',
      'bookSearchToken',
      'tmdbApiToken',
      'bangumiAccessToken',
      'cloudToken'
    ]) {
      expect(keys, contains("'$key'"));
    }
  });

  test(
      'restore keeps local S3 configuration and disables safety backup pruning',
      () {
    final source =
        File('lib/pages/sync/s3_backup_page.dart').readAsStringSync();
    expect(source, contains('performLocalAutoBackup(pruneOldBackups: false)'));
    expect(source, contains('restoreFromZipFile(file.path)'));
    expect(source, isNot(contains('exportDataWithImages')));
    final restore =
        File('lib/services/sync/backup_service.dart').readAsStringSync();
    final start =
        restore.indexOf('static const Set<String> _deviceOnlyPrefsKeys');
    final end = restore.indexOf('Future<void> _restoreSharedPrefs', start);
    expect(restore.substring(start, end), isNot(contains('s3_backup')));
  });
}

Object _object(String key, int size) =>
    Object(null, key, DateTime.utc(2026), null, size, null);

ListObjectsV2Output _page(List<Object> objects,
    {bool truncated = false, String? token}) {
  return ListObjectsV2Output()
    ..contents = objects
    ..isTruncated = truncated
    ..nextContinuationToken = token;
}

class _FakeMinio implements Minio {
  final pages = <ListObjectsV2Output>[];
  final tokens = <String?>[];
  final prefixes = <String>[];
  Uint8List data = Uint8List(0);
  int statCalls = 0;
  bool? retrieveAcls;
  bool headForbidden = false;

  @override
  Future<ListObjectsV2Output> listObjectsV2Query(
      String bucket,
      String prefix,
      String? continuationToken,
      String delimiter,
      int? maxKeys,
      String? startAfter) async {
    tokens.add(continuationToken);
    prefixes.add(prefix);
    return pages.removeAt(0);
  }

  @override
  Future<MinioByteStream> getObject(String bucket, String object) async =>
      MinioByteStream.fromStream(
          stream: Stream.value(data), contentLength: data.length);

  @override
  Future<StatObjectResult> statObject(String bucket, String object,
      {bool retrieveAcls = true}) async {
    statCalls++;
    this.retrieveAcls = retrieveAcls;
    final status = headForbidden ? 403 : 404;
    final code = headForbidden ? 'Forbidden' : 'Not Found';
    final response = MinioResponse.bytes(Uint8List(0), status);
    throw MinioS3Error(code, Error(code, null, code, null), response);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RetentionService extends S3BackupService {
  _RetentionService(this.entries);
  final List<S3BackupEntry> entries;
  final events = <String>[];
  final deleted = <String>[];
  bool failUpload = false;
  bool failList = false;
  bool failDelete = false;
  int? failDeleteAfter;

  @override
  Future<void> upload(S3Config config, File file, String key,
      {void Function(int sent, int total)? onProgress}) async {
    events.add('upload');
    if (failUpload) throw const S3BackupException('upload failed');
  }

  @override
  Future<List<S3BackupEntry>> listBackups(S3Config config) async {
    events.add('list');
    if (failList) throw const S3BackupException('list failed');
    return entries;
  }

  @override
  Future<void> delete(S3Config config, String key) async {
    events.add('delete');
    if (failDelete || deleted.length == failDeleteAfter) {
      throw const S3BackupException('delete failed');
    }
    deleted.add(key);
  }
}
