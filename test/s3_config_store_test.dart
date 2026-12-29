import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/services/sync/s3_config_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

S3Config config(
        {String endpoint = 'https://s3.example.com',
        String bucket = 'backups',
        String prefix = 'mooknote/backups/',
        String region = 'us-east-1'}) =>
    S3Config(
      endpoint: endpoint,
      bucket: bucket,
      region: region,
      accessKey: 'test-access',
      secretKey: 'test-secret',
      prefix: prefix,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  test('configuration is stored together in secure storage, not preferences',
      () async {
    final store = S3ConfigStore();
    await store.save(config(prefix: '/photos/backup/'));
    final restored = (await store.load())!;
    expect(restored.secretKey, 'test-secret');
    expect(restored.prefix, 'photos/backup/');
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    await store.clear();
    expect(await store.load(), isNull);
  });

  test('invalid save preserves previously saved credentials', () async {
    final store = S3ConfigStore();
    await store.save(config());
    await expectLater(
        store.save(config(endpoint: 'https://user:pass@example.com')),
        throwsA(isA<S3BackupException>()));
    expect((await store.load())!.endpoint, 'https://s3.example.com');
  });

  for (final endpoint in [
    'https://user:pass@example.com',
    'https://example.com/bucket',
    'https://example.com?key=secret',
    'https://example.com/#x',
    'not-a-url'
  ]) {
    test('rejects unsafe endpoint $endpoint', () {
      expect(() => config(endpoint: endpoint).validate(),
          throwsA(isA<S3BackupException>()));
    });
  }
  test('accepts HTTP and HTTPS custom ports and normalizes prefix', () {
    final minio = config(endpoint: 'http://192.168.1.10:9000');
    minio.validate();
    expect(minio.usesHttp, isTrue);
    expect(config(endpoint: 'https://localhost:9000/').usesHttp, isFalse);
    expect(config(prefix: '/foo/bar/').normalizedPrefix, 'foo/bar/');
    expect(config(prefix: '').normalizedPrefix, '');
  });
  test('region is optional and defaults to us-east-1 for signing', () {
    final minio = config(region: '');
    minio.validate();
    expect(minio.signingRegion, 'us-east-1');
    expect(config(region: ' auto ').signingRegion, 'auto');
  });

  test('rejects invalid bucket and traversal prefix', () {
    for (final value in [
      config(bucket: 'UPPER'),
      config(bucket: 'ab'),
      config(bucket: '127.0.0.1'),
      config(prefix: '../other')
    ]) {
      expect(value.validate, throwsA(isA<S3BackupException>()));
    }
  });
  test('exception string shows its safe message', () {
    const error = S3BackupException('无法连接存储服务');
    expect(error.toString(), '无法连接存储服务');
  });

  test('corrupt storage reports safe error without leaking its contents',
      () async {
    FlutterSecureStorage.setMockInitialValues({
      S3ConfigStore.storageKey: jsonEncode({'secretKey': 'must-not-leak'}),
    });
    await expectLater(
        S3ConfigStore().load(),
        throwsA(isA<S3BackupException>().having(
            (e) => e.message, 'message', isNot(contains('must-not-leak')))));
  });
}
