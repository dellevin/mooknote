import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import '../../../data/database_helper.dart';
import 'inc_entities.dart';
import 'inc_protocol.dart';
import 'inc_remote_store.dart';
import 'inc_row_codec.dart';

/// manifest 构建：首次基线与 compaction 共用
class IncManifestBuilder {
  static const int _chunkSize = 250;
  static const int _blobConcurrency = 4;

  /// 从本地全量数据构建 manifest。
  /// [imageMap] 为已知图片映射：首建为空（现场扫描+上传），压实时传入合并后的映射。
  /// [tombstones] 为已知删除墓碑：随 manifest 携带，保证压实后删除仍能传播。
  static Future<Manifest> buildFromLocal({
    required IncRemoteStore remote,
    required IncRowCodec codec,
    required int version,
    required String clientId,
    required List<String> foldedDeltas,
    required Map<String, String> imageMap,
    List<TombstoneEntry> tombstones = const [],
  }) async {
    final chunks = <String, List<ChunkIndex>>{};
    final images = Map<String, String>.from(imageMap);

    for (final spec in IncEntities.entities) {
      final db = await DatabaseHelper.instance.database;
      final rows = await db.query(spec.table);
      final index = <ChunkIndex>[];

      // 预取该实体全部子组行，按父 id 分桶
      final groupsByParent =
          <String, Map<String, List<Map<String, dynamic>>>>{};
      for (final groupKey in spec.groups.keys) {
        final gspec = IncEntities.groupSpecOf(groupKey)!;
        // 历史上残留的 is_deleted=1 行不得进入基线，
        // 否则压实后会随分块扩散到所有客户端永久残留
        final softWhere = const {
          'movie_episodes',
          'book_chapters',
          'game_levels',
          'movie_posters',
          'game_screenshots',
        }.contains(groupKey)
            ? 'is_deleted = 0'
            : null;
        final groupRows = await db.query(groupKey, where: softWhere);
        for (final gr in groupRows) {
          groupsByParent
              .putIfAbsent(gr[gspec.parentColumn] as String, () => {})
              .putIfAbsent(groupKey, () => [])
              .add(gr);
        }
      }

      final pendingChunkUploads = <Future<bool>>[];
      final pendingChunkHashes = <String>[];

      Future<void> flushChunkUploads() async {
        if (pendingChunkUploads.isEmpty) return;
        final results = await Future.wait(pendingChunkUploads);
        for (var j = 0; j < results.length; j++) {
          if (!results[j]) {
            throw StateError(
              '分块上传失败: ${spec.table} ${pendingChunkHashes[j]}',
            );
          }
        }
        pendingChunkUploads.clear();
        pendingChunkHashes.clear();
      }

      for (var i = 0; i < rows.length; i += _chunkSize) {
        final slice = rows.sublist(
          i,
          i + _chunkSize > rows.length ? rows.length : i + _chunkSize,
        );
        // 仅携带本分片父行的子组
        final sliceGroups = <String, List<Map<String, dynamic>>>{};
        for (final r in slice) {
          final g = groupsByParent[r['id'] as String];
          if (g == null) continue;
          g.forEach((k, v) {
            sliceGroups.putIfAbsent(k, () => []).addAll(v);
          });
        }
        final blobBytes = utf8.encode(jsonEncode({
          't': spec.table,
          'rows': slice,
          if (sliceGroups.isNotEmpty) 'g': sliceGroups,
        }));
        final hash = sha256.convert(blobBytes).toString();
        pendingChunkHashes.add(hash);
        pendingChunkUploads.add(
          remote.putBlob(hash, Uint8List.fromList(blobBytes)),
        );
        index.add(ChunkIndex(
          hash: hash,
          ids: slice.map((r) => r['id'] as String).toList(),
        ));
        if (pendingChunkUploads.length >= _blobConcurrency) {
          await flushChunkUploads();
        }
      }
      await flushChunkUploads();
      chunks[spec.table] = index;

      // 现场扫描图片（首建基线），以小规模并发覆盖 WebDAV 往返等待。
      final imageLogicals = <String>{};
      for (final row in rows) {
        for (final logical in codec.referencedLogical(row, spec)) {
          if (!images.containsKey(logical)) imageLogicals.add(logical);
        }
      }
      final pendingImages = imageLogicals.toList();
      for (var start = 0;
          start < pendingImages.length;
          start += _blobConcurrency) {
        final end = start + _blobConcurrency > pendingImages.length
            ? pendingImages.length
            : start + _blobConcurrency;
        await Future.wait([
          for (var j = start; j < end; j++)
            () async {
              final logical = pendingImages[j];
              final file = File(codec.localPathOf(logical));
              if (!await file.exists()) return;
              final bytes = await file.readAsBytes();
              final hash = sha256.convert(bytes).toString();
              // 上传失败必须中止：残缺图片映射会导致压实后图片引用丢失
              if (!await remote.putBlob(hash, bytes)) {
                throw StateError('图片上传失败: $logical');
              }
              images[logical] = hash;
            }(),
        ]);
      }
    }

    return Manifest(
      version: version,
      createdAt: DateTime.now().toUtc().toIso8601String(),
      clientId: clientId,
      foldedDeltas: foldedDeltas,
      chunks: chunks,
      images: images,
      tombstones: tombstones,
    );
  }
}
