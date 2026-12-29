import 'dart:convert';

import 'package:archive/archive_io.dart';

import 's3_config_store.dart';

/// 在 isolate 中预检下载归档；校验完成前不触碰数据库或正式图片目录。
void validateS3Backup(String zipPath) {
  final input = InputFileStream(zipPath);
  try {
    final archive = ZipDecoder().decodeBuffer(input);
    final dataFile = archive.findFile('data.json');
    if (dataFile == null || dataFile.size > 64 * 1024 * 1024) {
      throw const S3BackupException('备份缺少 data.json 或数据文件超过 64 MB');
    }
    var expandedSize = 0;
    for (final entry in archive.files) {
      expandedSize += entry.size;
      if (entry.size > 256 * 1024 * 1024 ||
          expandedSize > 8 * 1024 * 1024 * 1024) {
        throw const S3BackupException('备份解压体积超过安全限制');
      }
      if (entry.isSymbolicLink ||
          entry.name.startsWith('/') ||
          entry.name.contains('\\') ||
          entry.name.contains(':') ||
          entry.name.split('/').contains('..')) {
        throw const S3BackupException('备份包含不安全的文件路径');
      }
    }
    final data = jsonDecode(utf8.decode(dataFile.content as List<int>));
    if (data is! Map<String, dynamic> ||
        data['appName'] != 'MookNote' ||
        data['version'] != 2 ||
        data['data'] is! Map<String, dynamic>) {
      throw const S3BackupException('备份格式或版本不受支持，未修改本地数据');
    }
    final tables = data['data'] as Map<String, dynamic>;
    if (!['movies', 'books', 'notes', 'games'].every(tables.containsKey) ||
        tables.values
            .any((rows) => rows is! List || rows.any((row) => row is! Map))) {
      throw const S3BackupException('备份数据结构不完整，未修改本地数据');
    }
    for (final entry in archive.files) {
      if (entry.isFile) {
        if (getCrc32(entry.content as List<int>) != entry.crc32) {
          throw const S3BackupException('备份校验失败，文件可能已损坏');
        }
        entry.clear();
      }
    }
  } on S3BackupException {
    rethrow;
  } catch (_) {
    throw const S3BackupException('备份校验失败，文件可能已损坏');
  } finally {
    input.closeSync();
  }
}
