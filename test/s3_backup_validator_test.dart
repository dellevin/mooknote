import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/services/sync/s3_backup_validator.dart';
import 'package:mooknote/services/sync/s3_config_store.dart';

void main() {
  late Directory directory;
  setUp(() async =>
      directory = await Directory.systemTemp.createTemp('s3_zip_test'));
  tearDown(() async => directory.delete(recursive: true));

  File archiveWith(Map<String, dynamic> data, {String dataName = 'data.json'}) {
    final archive = Archive();
    final bytes = utf8.encode(jsonEncode(data));
    archive.addFile(ArchiveFile(dataName, bytes.length, bytes));
    final zipBytes = ZipEncoder().encode(archive);
    final file = File('${directory.path}/${dataName.replaceAll('/', '_')}.zip');
    file.writeAsBytesSync(zipBytes!);
    return file;
  }

  final validData = {
    'appName': 'MookNote',
    'version': 2,
    'data': {'movies': [], 'books': [], 'notes': [], 'games': []},
  };

  test('accepts a structurally valid backup before restore', () {
    validateS3Backup(archiveWith(validData).path);
  });

  test('rejects wrong app/version and incomplete table data', () {
    expect(
        () => validateS3Backup(
            archiveWith({...validData, 'appName': 'Other'}).path),
        throwsA(isA<S3BackupException>()));
    expect(
        () => validateS3Backup(archiveWith({
              ...validData,
              'data': {'movies': [], 'books': []},
            }).path),
        throwsA(isA<S3BackupException>()));
  });

  test('rejects an archive without data.json and malformed JSON', () {
    final archive = Archive()..addFile(ArchiveFile('images/a.jpg', 2, [1, 2]));
    final file = File('${directory.path}/no_data.zip')
      ..writeAsBytesSync(ZipEncoder().encode(archive)!);
    expect(
        () => validateS3Backup(file.path), throwsA(isA<S3BackupException>()));
    expect(() => validateS3Backup(archiveWith({'broken': true}).path),
        throwsA(isA<S3BackupException>()));
  });

  test('rejects path traversal entries', () {
    final archive = Archive()
      ..addFile(ArchiveFile(
          'data.json',
          utf8.encode(jsonEncode(validData)).length,
          utf8.encode(jsonEncode(validData))))
      ..addFile(ArchiveFile('../escape.jpg', 1, [1]));
    final file = File('${directory.path}/traversal.zip')
      ..writeAsBytesSync(ZipEncoder().encode(archive)!);
    expect(
        () => validateS3Backup(file.path), throwsA(isA<S3BackupException>()));
  });
}
