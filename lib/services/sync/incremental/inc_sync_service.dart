import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../../../data/database_helper.dart';
import '../../../data/detail_page/detail_page_activation_normalizer.dart';
import '../../../utils/image_path_helper.dart';
import '../../../l10n/app_strings.dart';
import 'inc_entities.dart';
import 'inc_manifest_builder.dart';
import 'inc_protocol.dart';
import 'inc_remote.dart';
import 'inc_remote_store.dart';
import 'inc_row_codec.dart';
import 'sync_identity.dart';
import 'sync_meta_store.dart';
import 'sync_tombstones.dart';

/// 增量同步结果
class IncSyncResult {
  final bool success;
  final String message;
  final int uploadedRecords;
  final int downloadedRecords;
  final int uploadedImages;
  final int downloadedImages;
  final int dedupImages;
  final bool needReload;
  final int manifestVersion;

  IncSyncResult({
    required this.success,
    required this.message,
    this.uploadedRecords = 0,
    this.downloadedRecords = 0,
    this.uploadedImages = 0,
    this.downloadedImages = 0,
    this.dedupImages = 0,
    this.needReload = false,
    this.manifestVersion = 0,
  });
}

class _Counters {
  int upRecords = 0;
  int downRecords = 0;
  int upImages = 0;
  int downImages = 0;
  int dedupImages = 0;
  int failedImages = 0;
}

/// 增量同步服务 v2：内容寻址 blob + manifest + 平铺 UUID delta，多客户端 LWW
///
/// 核心原理：LWW 合并幂等且可交换——同一批变更无论按什么顺序应用、
/// 应用几遍，结果都一样。因此不需要序号与水位，本地只需记住
/// "哪些 delta 文件名已应用过"（appliedDeltas）。
class IncSyncService {
  static final IncSyncService instance = IncSyncService._internal();

  static const int _blobConcurrency = 4;
  final Future<IncRemoteStore> Function() _remoteFactory;
  final SyncMetaStore _meta;
  final String _channel;

  IncSyncService._internal({
    Future<IncRemoteStore> Function()? remoteFactory,
    SyncMetaStore? meta,
    String channel = 'webdav',
  })  : _remoteFactory = remoteFactory ?? IncRemote.create,
        _meta = meta ?? const SyncMetaStore.legacy(),
        _channel = channel;

  /// 每个远端渠道拥有独立基线；所有实例共享同一把进程内同步锁。
  factory IncSyncService.custom({
    required String channel,
    required Future<IncRemoteStore> Function() remoteFactory,
  }) {
    return IncSyncService._internal(
      remoteFactory: remoteFactory,
      meta: SyncMetaStore.forChannel(channel),
      channel: channel,
    );
  }

  static bool _isSyncing = false;
  bool get isSyncing => _isSyncing;

  Future<IncSyncResult> upload() => _run(push: true);
  Future<IncSyncResult> download() => _run(push: false);

  /// 重置本地基线状态并重新拉取（用于修复历史卡死的同步状态）
  Future<IncSyncResult> reDownload() => _run(push: false, resetBaseline: true);

  /// 恢复模式下载：以云端为准强制覆盖本地（本地新增未上传的数据保留）。
  /// 用于误删后拉回云端状态。
  Future<IncSyncResult> restoreDownload() async {
    if (_isSyncing) {
      return IncSyncResult(success: false, message: '同步正在进行中，请稍后再试'.tr);
    }
    _isSyncing = true;

    final counters = _Counters();
    final syncStart = DateTime.now().toUtc().toIso8601String();
    IncRemoteStore? remote;

    try {
      remote = await _remoteFactory();
      final appDir = await ImagePathHelper.getAppDir();
      final codec = IncRowCodec(path.join(appDir, 'images'));

      final manifest = await remote.getManifest();
      if (manifest == null) {
        return IncSyncResult(success: false, message: '云端没有增量基线数据'.tr);
      }

      var imageMap = await _meta.getImageMap();
      imageMap.addAll(manifest.images);
      final localWins = <String>{}; // force 模式下不使用，仅满足签名
      // 仅跟踪云端版本，不能拿本机时间戳阻止强制恢复；旧 delta 也不能覆盖新快照。
      final snapshotVersions = <String, ({String? ts, String clientId})>{};

      // 1) 强制应用全部 manifest 分块（无视 seen 与时间戳）
      final seen = <String>{};
      var failedChunks = 0;
      for (final spec in IncEntities.entities) {
        for (final chunk in manifest.chunks[spec.table] ?? []) {
          final bytes = await remote.getBlob(chunk.hash);
          if (bytes == null) {
            debugPrint('[Inc2] 恢复: 分块拉取失败 ${chunk.hash}');
            failedChunks++;
            continue;
          }
          try {
            final obj = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
            final groupsBucket = _bucketGroups(obj);
            for (final r in obj['rows'] as List) {
              final row = Map<String, dynamic>.from(r as Map);
              snapshotVersions['${spec.table}|${row['id']}'] = (
                ts: row[spec.tsColumn] as String?,
                clientId: manifest.clientId,
              );
              await _mergeUpsert(
                spec: spec,
                incomingRow: row,
                origin: manifest.clientId,
                incomingTs: row[spec.tsColumn] as String?,
                groups: groupsBucket[row['id'] as String],
                counters: counters,
                localWins: localWins,
                codec: codec,
                remote: remote,
                imageMap: imageMap,
                force: true,
              );
            }
            seen.add(chunk.hash);
          } catch (e) {
            debugPrint('[Inc2] 恢复: 分块应用失败: $e');
            failedChunks++;
          }
        }
      }
      // 分块缺失时继续对账会把未恢复的数据误判为"远程已删"，必须中止
      if (failedChunks > 0) {
        return IncSyncResult(
          success: false,
          message: '恢复中止：{n} 个数据分块拉取失败，请检查网络后重试'.trf({'n': failedChunks}),
        );
      }

      // 1.5) 应用 manifest 携带的墓碑（LWW：时间戳比删除更新的行保留）
      for (final t in manifest.tombstones) {
        if (IncEntities.specOf(t.table) == null) continue;
        final key = '${t.table}|${t.id}';
        final previous = snapshotVersions[key];
        if (previous == null ||
            _remoteWins(previous.ts, t.ts, t.clientId, previous.clientId)) {
          snapshotVersions[key] = (ts: t.ts, clientId: t.clientId);
        }
        await _mergeDelete(
          table: t.table,
          id: t.id,
          incomingTs: t.ts,
          origin: t.clientId,
          counters: counters,
          localWins: localWins,
        );
      }

      // 2) 对账：本地有而 manifest 没有的记录（且非待推送）视为远程已删
      await _reconcile(
        manifest: manifest,
        counters: counters,
      );

      // 3) 强制应用全部未折叠 delta（已折叠的内容在 manifest 分块里）
      final names = await remote.listDeltaNames();
      if (names == null) {
        return IncSyncResult(success: false, message: '无法读取远程增量列表，同步中止'.tr);
      }
      final folded = manifest.foldedDeltas.toSet();
      final applied = <String>{};
      var failedDeltas = 0;
      final restoreOps = <({DeltaOp op, String clientId})>[];
      for (final name in names) {
        if (folded.contains(name)) continue;
        final delta = await remote.getDelta(name);
        if (delta == null) {
          debugPrint('[Inc2] 恢复: delta 拉取失败 $name');
          failedDeltas++;
          continue;
        }
        imageMap.addAll(delta.images);
        for (final op in delta.ops) {
          if (IncEntities.specOf(op.table) == null) continue;
          restoreOps.add((op: op, clientId: delta.clientId));
        }
        applied.add(name);
      }

      // delta 缺失时不能落盘同步状态：否则缺失部分永远无法再被拉取
      if (failedDeltas > 0) {
        return IncSyncResult(
          success: false,
          message: '恢复中止：{n} 个增量文件拉取失败，请检查网络后重试'.trf({'n': failedDeltas}),
        );
      }

      // UUID 文件名及包创建时间都不代表记录版本。按 op 时间由旧到新强制恢复，
      // 同时覆盖删除和仅子组变更；同时间戳按协议使用 clientId 决胜。
      restoreOps.sort((a, b) {
        final cmp = DateTime.parse(a.op.ts).compareTo(DateTime.parse(b.op.ts));
        return cmp != 0 ? cmp : a.clientId.compareTo(b.clientId);
      });
      for (final entry in restoreOps) {
        final op = entry.op;
        final spec = IncEntities.specOf(op.table)!;
        final snapshot = snapshotVersions['${op.table}|${op.id}'];
        if (snapshot != null &&
            !_remoteWins(snapshot.ts, op.ts, entry.clientId, snapshot.clientId)) {
          continue;
        }
        if (op.deleted) {
          await _mergeDelete(
            table: op.table,
            id: op.id,
            incomingTs: op.ts,
            origin: entry.clientId,
            counters: counters,
            localWins: localWins,
            force: true,
          );
        } else if (op.row != null) {
          await _mergeUpsert(
            spec: spec,
            incomingRow: op.row!,
            origin: entry.clientId,
            incomingTs: op.ts,
            groups: op.groups,
            counters: counters,
            localWins: localWins,
            codec: codec,
            remote: remote,
            imageMap: imageMap,
            force: true,
          );
        } else if (op.groups != null) {
          await _mergeGroupsOnly(
            spec: spec,
            parentId: op.id,
            incomingTs: op.ts,
            groups: op.groups!,
            origin: entry.clientId,
            counters: counters,
            localWins: localWins,
            codec: codec,
            remote: remote,
            imageMap: imageMap,
            force: true,
          );
        }
      }

      final db = await DatabaseHelper.instance.database;
      await db.transaction(DetailPageActivationNormalizer.normalize);

      // 4) 收尾：本地状态对齐到刚恢复的云端状态
      await _meta.set(SyncMetaStore.manifestVersion, '${manifest.version}');
      await _meta.setSeenChunks(seen);
      await _meta.setAppliedDeltas(applied);
      await _meta.setImageMap(imageMap);
      await _meta.set(SyncMetaStore.lastSync, syncStart);

      return IncSyncResult(
        success: true,
        message: counters.failedImages > 0
            ? '恢复完成，但有 {n} 张图片下载失败，再次执行恢复可重试'.trf({'n': counters.failedImages})
            : '恢复完成'.tr,
        downloadedRecords: counters.downRecords,
        downloadedImages: counters.downImages,
        needReload: counters.downRecords > 0,
        manifestVersion: manifest.version,
      );
    } catch (e) {
      debugPrint('[Inc2] 恢复异常: $e');
      return IncSyncResult(success: false, message: '恢复失败: {e}'.trf({'e': e}));
    } finally {
      remote?.close();
      _isSyncing = false;
    }
  }

  /// 强制推送：先删除云端全部增量数据（delta + manifest），再以本地为准重建云端基线。
  /// 其他设备下次同步时按新基线合并（其他设备较新的修改仍按 LWW 保留）。
  /// 用于云端数据异常时以本机为准修复云端。
  Future<IncSyncResult> forcePush() async {
    if (_isSyncing) {
      return IncSyncResult(success: false, message: '同步正在进行中，请稍后再试'.tr);
    }
    _isSyncing = true;

    final syncStart = DateTime.now().toUtc().toIso8601String();
    IncRemoteStore? remote;

    try {
      final clientId = await SyncIdentity.clientId();
      remote = await _remoteFactory();
      final appDir = await ImagePathHelper.getAppDir();
      final codec = IncRowCodec(path.join(appDir, 'images'));

      final db = await DatabaseHelper.instance.database;
      await db.transaction(DetailPageActivationNormalizer.normalize);

      // 版本号取自旧 manifest（保持单调递增，其他设备才能识别为新基线）
      final prev = await remote.getManifest();
      final newVersion = (prev?.version ?? 0) + 1;

      // 先构建并上传新基线，成功后再清理云端旧 delta。
      // 若构建/上传中途失败，云端旧基线仍然完整可用；
      // 旧 delta 残留无害——LWW 合并幂等，其他设备重复应用结果相同。
      // 全新基线只携带本地墓碑（云端旧墓碑随 manifest 覆盖而替换）
      final tombRows = await SyncTombstones.all(_channel);

      final built = await IncManifestBuilder.buildFromLocal(
        remote: remote,
        codec: codec,
        version: newVersion,
        clientId: clientId,
        foldedDeltas: const [],
        imageMap: {},
        tombstones: tombRows.map((r) => _tombEntryFromRow(r)).toList(),
      );
      if (!await remote.putManifest(built)) {
        return IncSyncResult(success: false, message: '上传基线失败'.tr);
      }

      // 新基线已就位（putManifest 覆盖旧 manifest），清理云端全部旧 delta，
      // 避免旧 delta 长期残留；清理失败不影响基线正确性
      final names = await remote.listDeltaNames();
      if (names != null) {
        await _deleteDeltas(remote, names);
      }

      // 本地状态对齐到新基线
      await SyncTombstones.clearEmbedded(_channel, tombRows);
      final imageCount = built.images.length;
      final recordCount = built.chunks.values
          .expand((list) => list)
          .fold<int>(0, (a, c) => a + c.ids.length);
      await _meta.set(SyncMetaStore.manifestVersion, '$newVersion');
      final seen = await _meta.getSeenChunks();
      for (final list in built.chunks.values) {
        for (final c in list) {
          seen.add(c.hash);
        }
      }
      await _meta.setSeenChunks(seen);
      await _meta.setAppliedDeltas({});
      await _meta.setImageMap(built.images);
      await _meta.set(SyncMetaStore.pushAfter, syncStart);
      await _meta.set(SyncMetaStore.lastSync, syncStart);

      return IncSyncResult(
        success: true,
        message: '推送完成'.tr,
        uploadedRecords: recordCount,
        uploadedImages: imageCount,
        manifestVersion: newVersion,
      );
    } catch (e) {
      debugPrint('[Inc2] 强制推送异常: $e');
      return IncSyncResult(success: false, message: '推送失败: {e}'.trf({'e': e}));
    } finally {
      remote?.close();
      _isSyncing = false;
    }
  }

  /// 获取增量同步状态信息（供 UI 显示）
  Future<Map<String, dynamic>> getInfo() async {
    final lastSync = await _meta.get(SyncMetaStore.lastSync);
    IncRemoteStore? remote;
    try {
      remote = await _remoteFactory();
      final manifest = await remote.getManifest();
      return {
        'lastSync': lastSync,
        'manifestVersion': manifest?.version,
      };
    } catch (_) {
      return {'lastSync': lastSync, 'manifestVersion': null};
    } finally {
      remote?.close();
    }
  }

  Future<IncSyncResult> _run(
      {required bool push,
      bool pull = true,
      bool resetBaseline = false}) async {
    if (_isSyncing) {
      return IncSyncResult(success: false, message: '同步正在进行中，请稍后再试'.tr);
    }
    _isSyncing = true;

    final counters = _Counters();
    final syncStart = DateTime.now().toUtc().toIso8601String();
    final totalWatch = Stopwatch()..start();
    IncRemoteStore? remote;

    try {
      // 基线重置必须在同步锁内执行，否则与在途同步竞态会把基线中途清零
      if (resetBaseline) {
        await _meta.set(SyncMetaStore.manifestVersion, '0');
        await _meta.setAppliedDeltas({});
      }
      final clientId = await SyncIdentity.clientId();
      remote = await _remoteFactory();
      final appDir = await ImagePathHelper.getAppDir();
      final codec = IncRowCodec(path.join(appDir, 'images'));

      final manifest = await remote.getManifest();

      // ── 情况1：远程尚无基线，本客户端成为首个客户端 ──
      if (manifest == null) {
        final db = await DatabaseHelper.instance.database;
        await db.transaction(DetailPageActivationNormalizer.normalize);
        final tombRows = await SyncTombstones.all(_channel);
        final built = await IncManifestBuilder.buildFromLocal(
          remote: remote,
          codec: codec,
          version: 1,
          clientId: clientId,
          foldedDeltas: const [],
          imageMap: {},
          tombstones: tombRows.map(_tombEntryFromRow).toList(),
        );
        final ok = await remote.putManifest(built);
        if (!ok) {
          return IncSyncResult(success: false, message: '上传基线失败'.tr);
        }
        // 墓碑已嵌入基线，本地记录可清除
        await SyncTombstones.clearEmbedded(_channel, tombRows);
        final imageCount = built.images.length;
        final recordCount = built.chunks.values
            .expand((list) => list)
            .fold<int>(0, (a, c) => a + c.ids.length);
        await _meta.set(SyncMetaStore.manifestVersion, '1');
        await _meta.setAppliedDeltas({});
        await _meta.setImageMap(built.images);
        await _meta.set(SyncMetaStore.pushAfter, syncStart);
        await _meta.set(SyncMetaStore.lastSync, syncStart);
        return IncSyncResult(
          success: true,
          message: '同步完成'.tr,
          uploadedRecords: recordCount,
          uploadedImages: imageCount,
          manifestVersion: 1,
        );
      }

      // ── 情况2：基线存在，拉取合并 ──
      final localV = await _meta.getInt(SyncMetaStore.manifestVersion) ?? 0;
      final isNewManifest = pull && localV < manifest.version;
      final localWins = <String>{};
      var imageMap = await _meta.getImageMap();
      var appliedDeltas = await _meta.getAppliedDeltas();
      var manifestApplied = true;

      if (isNewManifest) {
        // 先合并 manifest 自带的图片映射（分块内记录可能引用同包新图片）
        imageMap.addAll(manifest.images);

        // 0) 应用 manifest 携带的墓碑：被压实折叠的删除只能通过这里传播
        for (final t in manifest.tombstones) {
          if (IncEntities.specOf(t.table) == null) continue;
          await _mergeDelete(
            table: t.table,
            id: t.id,
            incomingTs: t.ts,
            origin: t.clientId,
            counters: counters,
            localWins: localWins,
          );
        }

        // 1) 应用新 manifest 的分块
        debugPrint('[Inc2] manifest v${manifest.version} 本地 v$localV，开始应用分块');
        final seen = await _meta.getSeenChunks();
        var chunkTotal = 0;
        for (final spec in IncEntities.entities) {
          final chunks = manifest.chunks[spec.table] ?? [];
          chunkTotal += chunks.length;
          final pendingChunks =
              chunks.where((chunk) => !seen.contains(chunk.hash)).toList();
          for (var start = 0;
              start < pendingChunks.length;
              start += _blobConcurrency) {
            final end = min(start + _blobConcurrency, pendingChunks.length);
            final payloads = await Future.wait([
              for (var i = start; i < end; i++)
                remote.getBlob(pendingChunks[i].hash),
            ]);
            for (var i = 0; i < payloads.length; i++) {
              final chunk = pendingChunks[start + i];
              final bytes = payloads[i];
              if (bytes == null) {
                debugPrint('[Inc2] 分块拉取失败: ${chunk.hash}');
                manifestApplied = false;
                continue;
              }
              try {
                final obj =
                    jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
                final groupsBucket = _bucketGroups(obj);
                final failedBefore = counters.failedImages;
                for (final r in obj['rows'] as List) {
                  final row = Map<String, dynamic>.from(r as Map);
                  await _mergeUpsert(
                    spec: spec,
                    incomingRow: row,
                    origin: manifest.clientId,
                    incomingTs: row[spec.tsColumn] as String?,
                    groups: groupsBucket[row['id'] as String],
                    counters: counters,
                    localWins: localWins,
                    codec: codec,
                    remote: remote,
                    imageMap: imageMap,
                  );
                }
                if (counters.failedImages == failedBefore) {
                  seen.add(chunk.hash);
                } else {
                  // 图片未下齐：不记入已见，下次同步重试该分块补齐图片
                  manifestApplied = false;
                }
              } catch (e) {
                debugPrint('[Inc2] chunk 应用失败: $e');
                manifestApplied = false;
              }
            }
          }
        }
        await _meta.setSeenChunks(seen);
        debugPrint(
            '[Inc2] 分块应用结束: 共 $chunkTotal 块, 完整=$manifestApplied, 下载 ${counters.downRecords} 条');

        // 2) 对账：硬删除不会出现在任何 delta/墓碑里，只能靠
        //    "manifest 有全量 ID 列表" 这一事实反向推断
        if (manifestApplied) {
          await _reconcile(manifest: manifest, counters: counters);
        }

        // 3) 已折叠的 delta 内容在分块里，从待应用集合中剔除
        appliedDeltas.removeAll(manifest.foldedDeltas);
        imageMap.addAll(manifest.images);
      }

      // 拉取远程增量列表（拉取合并与压实检查共用）
      final names = await remote.listDeltaNames();
      if (names == null) {
        return IncSyncResult(success: false, message: '无法读取远程增量列表，同步中止'.tr);
      }

      var allDeltasClean = true;
      if (pull) {
        // 4) 应用未见过的 delta（LWW 幂等可交换，无需排序）
        final folded = manifest.foldedDeltas.toSet();
        final pending = names
            .where((n) => !appliedDeltas.contains(n) && !folded.contains(n))
            .toList();
        debugPrint('[Inc2] 待应用 delta: ${pending.length} 个');

        for (var start = 0; start < pending.length; start += _blobConcurrency) {
          final end = min(start + _blobConcurrency, pending.length);
          final deltas = await Future.wait([
            for (var i = start; i < end; i++) remote.getDelta(pending[i]),
          ]);
          for (var i = 0; i < deltas.length; i++) {
            final name = pending[start + i];
            final delta = deltas[i];
            if (delta == null) {
              // 拉取失败：不记入已应用，下次同步重试
              allDeltasClean = false;
              continue;
            }
            // 先合并本包图片映射，保证同包内新图片可下载
            imageMap.addAll(delta.images);
            final failedBefore = counters.failedImages;
            for (final op in delta.ops) {
              final spec = IncEntities.specOf(op.table);
              if (spec == null) continue;
              if (op.deleted) {
                await _mergeDelete(
                  table: op.table,
                  id: op.id,
                  incomingTs: op.ts,
                  origin: delta.clientId,
                  counters: counters,
                  localWins: localWins,
                );
              } else if (op.row != null) {
                await _mergeUpsert(
                  spec: spec,
                  incomingRow: op.row!,
                  origin: delta.clientId,
                  incomingTs: op.ts,
                  groups: op.groups,
                  counters: counters,
                  localWins: localWins,
                  codec: codec,
                  remote: remote,
                  imageMap: imageMap,
                );
              } else if (op.groups != null) {
                // 仅子组变更：父行保持本地不变，只替换子组
                await _mergeGroupsOnly(
                  spec: spec,
                  parentId: op.id,
                  incomingTs: op.ts,
                  groups: op.groups!,
                  origin: delta.clientId,
                  counters: counters,
                  localWins: localWins,
                  codec: codec,
                  remote: remote,
                  imageMap: imageMap,
                );
              }
            }
            if (counters.failedImages == failedBefore) {
              appliedDeltas.add(name);
            } else {
              // 图片未下齐：不记入已应用，下次同步重试该 delta 补齐图片
              allDeltasClean = false;
            }
          }
        }
        await _meta.setAppliedDeltas(appliedDeltas);
        await _meta.setImageMap(imageMap);
        // 分块未完整应用时不推进版本，下次同步会重试缺失分块
        await _meta.set(
          SyncMetaStore.manifestVersion,
          manifestApplied ? '${manifest.version}' : '$localV',
        );

        // 拉取/恢复不能推进推送水位：本地独有的旧记录仍需首次上传。
        // 首次推送允许幂等回传远端记录，水位只在上传成功后更新。
      }

      final db = await DatabaseHelper.instance.database;
      await db.transaction(DetailPageActivationNormalizer.normalize);

      // 保留已成功拉取的进度供重试，但不能把不完整拉取报告为成功或继续推送。
      if (!manifestApplied || !allDeltasClean) {
        return IncSyncResult(
          success: false,
          message: '同步未完成：部分数据或图片下载失败，请检查网络后重试'.tr,
          downloadedRecords: counters.downRecords,
          downloadedImages: counters.downImages,
          needReload: counters.downRecords > 0,
          manifestVersion: manifestApplied ? manifest.version : localV,
        );
      }

      // ── 推送本地变更 ──
      if (push) {
        await _push(
          remote: remote,
          codec: codec,
          clientId: clientId,
          localWins: localWins,
          counters: counters,
          appliedDeltas: appliedDeltas,
        );
      }

      await _meta.set(SyncMetaStore.lastSync, syncStart);

      // ── 压实检查：本地已完全对齐 manifest（分块与 delta 全部应用成功）
      //    时才允许压实，否则会把未应用的变更从远程抹掉 ──
      if (pull &&
          manifestApplied &&
          allDeltasClean &&
          localV == manifest.version &&
          names.length > 50) {
        await _compact(
          remote: remote,
          codec: codec,
          clientId: clientId,
          deltaNames: names,
        );
      }

      final anyChange = counters.upRecords > 0 || counters.downRecords > 0;
      return IncSyncResult(
        success: true,
        message: anyChange ? '同步完成'.tr : '没有新的变更'.tr,
        uploadedRecords: counters.upRecords,
        downloadedRecords: counters.downRecords,
        uploadedImages: counters.upImages,
        downloadedImages: counters.downImages,
        dedupImages: counters.dedupImages,
        needReload: counters.downRecords > 0,
        manifestVersion: manifest.version,
      );
    } catch (e) {
      debugPrint('[Inc2] 同步异常: $e');
      return IncSyncResult(success: false, message: '同步失败: {e}'.trf({'e': e}));
    } finally {
      remote?.close();
      debugPrint('[Inc2] 同步总耗时 ${totalWatch.elapsedMilliseconds}ms');
      _isSyncing = false;
    }
  }

  // ── 对账 ────────────────────────────────────────────

  /// 应用新 manifest 后：本地存在但 manifest 中不存在的记录，
  /// 说明已在其他设备被硬删除（硬删除不进 delta/墓碑，只有这里能发现）。
  ///
  /// 保守保留策略（宁可不删，不可误删）：
  /// - 从未推送过（pushAfter == null）：无法区分"本地新增"与"远程已删"，整体跳过
  /// - 行时间戳 > pushAfter：本地待推送的变更，保留
  /// - 行时间戳 >= manifest.createdAt：manifest 快照之后才动的，保留
  /// - 时间戳无法解析：保留
  /// 对账删除不记墓碑（删除事实已在 manifest 中体现）。
  Future<void> _reconcile({
    required Manifest manifest,
    required _Counters counters,
  }) async {
    final pushAfter = await _meta.get(SyncMetaStore.pushAfter);
    if (pushAfter == null) {
      debugPrint('[Inc2] 对账跳过：本设备尚未推送过');
      return;
    }
    final pa = DateTime.tryParse(pushAfter);
    final mc = DateTime.tryParse(manifest.createdAt);
    final db = await DatabaseHelper.instance.database;

    var removed = 0;
    for (final spec in IncEntities.entities) {
      final manifestIds = <String>{};
      for (final chunk in manifest.chunks[spec.table] ?? []) {
        manifestIds.addAll(chunk.ids);
      }
      final localRows = await db.query(spec.table);
      for (final row in localRows) {
        final id = row['id'] as String;
        if (manifestIds.contains(id)) continue;
        final tsStr = row[spec.tsColumn] as String?;
        final ts = tsStr == null ? null : DateTime.tryParse(tsStr);
        if (ts == null) continue; // 无法解析 → 保留
        if (pa == null || ts.isAfter(pa)) continue; // 待推送 → 保留
        if (mc == null || !ts.isBefore(mc)) continue; // 快照后才动 → 保留
        await db.delete(spec.table, where: 'id = ?', whereArgs: [id]);
        // 与 _mergeDelete 保持一致：父行对账删除时级联子组
        for (final groupKey in spec.groups.keys) {
          final gspec = IncEntities.groupSpecOf(groupKey);
          if (gspec == null) continue;
          await db.delete(groupKey,
              where: '${gspec.parentColumn} = ?', whereArgs: [id]);
        }
        removed++;
        counters.downRecords++;
      }
    }
    if (removed > 0) debugPrint('[Inc2] 对账删除 $removed 条本地多余记录');
  }

  // ── 合并：upsert ────────────────────────────────────

  /// 分块 JSON 中的子组按父 id 分桶
  static Map<String, Map<String, List<Map<String, dynamic>>>> _bucketGroups(
    Map<String, dynamic> obj,
  ) {
    final groupsBucket = <String, Map<String, List<Map<String, dynamic>>>>{};
    final groupsObj = (obj['g'] as Map<String, dynamic>?) ?? {};
    groupsObj.forEach((gt, rows) {
      final gspec = IncEntities.groupSpecOf(gt);
      if (gspec == null) return;
      for (final r in rows as List) {
        final row = Map<String, dynamic>.from(r as Map);
        groupsBucket
            .putIfAbsent(row[gspec.parentColumn] as String, () => {})
            .putIfAbsent(gt, () => [])
            .add(row);
      }
    });
    return groupsBucket;
  }

  Future<void> _mergeUpsert({
    required IncEntitySpec spec,
    required Map<String, dynamic> incomingRow,
    required String origin,
    required String? incomingTs,
    required Map<String, List<Map<String, dynamic>>>? groups,
    required _Counters counters,
    required Set<String> localWins,
    required IncRowCodec codec,
    required IncRemoteStore remote,
    required Map<String, String> imageMap,
    bool force = false,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final localRows = await db
        .query(spec.table, where: 'id = ?', whereArgs: [incomingRow['id']]);
    final local = localRows.isEmpty ? null : localRows.first;
    final ownId = SyncIdentity.cachedClientId;

    if (local != null && !force) {
      final wins = _remoteWins(
        local[spec.tsColumn] as String?,
        incomingTs,
        origin,
        ownId,
      );
      // 时间戳相同但行内容一致（父行未改），仍应应用随包携带的新子组
      if (!wins &&
          !_rowsEqual(
            _normalizeForCompare(local, spec),
            _normalizeForCompare(incomingRow, spec),
          )) {
        localWins.add('${spec.table}|${incomingRow['id']}');
        return;
      }
      // 行内容相同也要继续补齐图片：上次可能仅下载了记录、图片尚未成功。
    }

    var localized = codec.localize(incomingRow, spec);
    if (spec.table == DetailPageActivationNormalizer.table) {
      localized = await db.transaction((txn) async {
        final prepared = await DetailPageActivationNormalizer.prepareIncoming(
          txn,
          localized,
        );
        await txn.insert(
          spec.table,
          prepared,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        return prepared;
      });
    } else {
      await db.insert(
        spec.table,
        localized,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }

    if (groups != null) {
      await _replaceGroups(
        parentId: incomingRow['id'] as String,
        groups: groups,
        codec: codec,
      );
    }

    counters.downRecords++;

    // 下载缺失图片
    final imageLogical = <String>{
      ...codec.referencedLogical(localized, spec),
    };
    if (groups != null) {
      for (final entry in groups.entries) {
        final imgCol = entry.key == 'movie_posters'
            ? 'poster_path'
            : entry.key == 'game_screenshots'
                ? 'screenshot_path'
                : null;
        final jsonCol = IncEntities.groupSpecOf(entry.key)?.imageJsonColumn;
        for (final r in entry.value) {
          if (imgCol != null) {
            final v = r[imgCol];
            if (v is String && v.isNotEmpty) {
              imageLogical.add(IncRowCodec.toLogical(v));
            }
          }
          if (jsonCol != null) {
            imageLogical
                .addAll(codec.logicalFromJsonList(r[jsonCol] as String?));
          }
        }
      }
    }
    await _downloadImages(
      remote: remote,
      codec: codec,
      logicals: imageLogical,
      imageMap: imageMap,
      counters: counters,
    );
  }

  // ── 合并：仅子组变更 ────────────────────────────────

  Future<void> _mergeGroupsOnly({
    required IncEntitySpec spec,
    required String parentId,
    required String incomingTs,
    required Map<String, List<Map<String, dynamic>>> groups,
    required String origin,
    required _Counters counters,
    required Set<String> localWins,
    required IncRowCodec codec,
    required IncRemoteStore remote,
    required Map<String, String> imageMap,
    bool force = false,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final localRows =
        await db.query(spec.table, where: 'id = ?', whereArgs: [parentId]);
    if (localRows.isEmpty) return; // 本地无父实体，忽略
    final local = localRows.first;
    final ownId = SyncIdentity.cachedClientId;

    if (!force &&
        !_remoteWins(
          local[spec.tsColumn] as String?,
          incomingTs,
          origin,
          ownId,
        )) {
      localWins.add('${spec.table}|$parentId');
      return;
    }

    await _replaceGroups(
      parentId: parentId,
      groups: groups,
      codec: codec,
    );
    counters.downRecords++;

    final imageLogical = <String>{};
    for (final entry in groups.entries) {
      final imgCol = entry.key == 'movie_posters'
          ? 'poster_path'
          : entry.key == 'game_screenshots'
              ? 'screenshot_path'
              : null;
      final jsonCol = IncEntities.groupSpecOf(entry.key)?.imageJsonColumn;
      for (final r in entry.value) {
        if (imgCol != null) {
          final v = r[imgCol];
          if (v is String && v.isNotEmpty) {
            imageLogical.add(IncRowCodec.toLogical(v));
          }
        }
        if (jsonCol != null) {
          imageLogical.addAll(
            codec.logicalFromJsonList(r[jsonCol] as String?),
          );
        }
      }
    }
    await _downloadImages(
      remote: remote,
      codec: codec,
      logicals: imageLogical,
      imageMap: imageMap,
      counters: counters,
    );
  }

  // ── 合并：删除 ──────────────────────────────────────

  Future<void> _mergeDelete({
    required String table,
    required String id,
    required String incomingTs,
    required String origin,
    required _Counters counters,
    required Set<String> localWins,
    bool force = false,
  }) async {
    final spec = IncEntities.specOf(table)!;
    final db = await DatabaseHelper.instance.database;
    final localRows = await db.query(table, where: 'id = ?', whereArgs: [id]);
    final local = localRows.isEmpty ? null : localRows.first;
    final ownId = SyncIdentity.cachedClientId;

    if (local != null &&
        !force &&
        !_remoteWins(
          local[spec.tsColumn] as String?,
          incomingTs,
          origin,
          ownId,
        )) {
      localWins.add('$table|$id');
      return;
    }

    if (local != null) {
      // 父行删除必须级联其整组子表，否则分集/章节/海报等子行在对端永久残留
      await db.delete(table, where: 'id = ?', whereArgs: [id]);
      for (final groupKey in spec.groups.keys) {
        final gspec = IncEntities.groupSpecOf(groupKey);
        if (gspec == null) continue;
        await db.delete(groupKey,
            where: '${gspec.parentColumn} = ?', whereArgs: [id]);
      }
      counters.downRecords++;
    }
    await SyncTombstones.recordRemote(table, id, incomingTs, origin);
  }

  /// 比较前将图片路径统一为逻辑路径（两设备绝对路径必然不同）
  Map<String, dynamic> _normalizeForCompare(
      Map<String, dynamic> row, IncEntitySpec spec) {
    final out = Map<String, dynamic>.from(row);
    for (final col in spec.imageColumns) {
      final v = out[col];
      if (v is String && v.isNotEmpty) out[col] = IncRowCodec.toLogical(v);
    }
    final jsonCol = spec.imageJsonColumn;
    if (jsonCol != null) {
      final v = out[jsonCol];
      if (v is String && v.isNotEmpty) {
        try {
          final list = (jsonDecode(v) as List)
              .whereType<String>()
              .map(IncRowCodec.toLogical)
              .toList();
          out[jsonCol] = jsonEncode(list);
        } catch (_) {}
      }
    }
    final mapCol = spec.imageJsonMapColumn;
    if (mapCol != null) {
      final v = out[mapCol];
      if (v is String && v.isNotEmpty) {
        try {
          final map = jsonDecode(v) as Map<String, dynamic>;
          final updated = Map<String, dynamic>.from(map);
          var changed = false;
          map.forEach((k, val) {
            if (val is String && IncRowCodec.isImagePath(val)) {
              updated[k] = IncRowCodec.toLogical(val);
              changed = true;
            } else if (val is List) {
              // 多图字段：列表内每个图片路径都要归一化，否则跨设备比较永远不相等
              updated[k] = [
                for (final e in val)
                  e is String && IncRowCodec.isImagePath(e)
                      ? IncRowCodec.toLogical(e)
                      : e,
              ];
              changed = true;
            }
          });
          if (changed) out[mapCol] = jsonEncode(updated);
        } catch (_) {}
      }
    }
    return out;
  }

  bool _rowsEqual(Map<String, dynamic> a, Map<String, dynamic> b) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key)) return false;
      final av = a[key];
      final bv = b[key];
      if (av is Map || av is List || bv is Map || bv is List) {
        if (jsonEncode(av) != jsonEncode(bv)) return false;
      } else if (av != bv) {
        return false;
      }
    }
    return true;
  }

  /// LWW 判定：远程较新返回 true；时间戳相同用 clientId 字典序兜底
  bool _remoteWins(
    String? localTs,
    String? remoteTs,
    String remoteClient,
    String ownClient,
  ) {
    if (localTs == null) return true;
    if (remoteTs == null) return false;
    final lt = DateTime.tryParse(localTs);
    final rt = DateTime.tryParse(remoteTs);
    if (lt == null || rt == null) return true;
    final cmp = rt.compareTo(lt);
    if (cmp != 0) return cmp > 0;
    return remoteClient.compareTo(ownClient) > 0;
  }

  /// 整组替换子表（子表行内图片路径同步本地化）
  Future<void> _replaceGroups({
    required String parentId,
    required Map<String, List<Map<String, dynamic>>> groups,
    required IncRowCodec codec,
  }) async {
    final db = await DatabaseHelper.instance.database;
    await db.transaction((txn) async {
      for (final entry in groups.entries) {
        final gspec = IncEntities.groupSpecOf(entry.key);
        if (gspec == null) continue;
        await txn.delete(
          entry.key,
          where: '${gspec.parentColumn} = ?',
          whereArgs: [parentId],
        );
        for (final r in codec.localizeGroupRows(entry.key, entry.value)) {
          await txn.insert(entry.key, r);
        }
      }
    });
  }

  Future<void> _downloadImages({
    required IncRemoteStore remote,
    required IncRowCodec codec,
    required Set<String> logicals,
    required Map<String, String> imageMap,
    required _Counters counters,
  }) async {
    final pending = logicals.toList();
    for (var start = 0; start < pending.length; start += _blobConcurrency) {
      final end = min(start + _blobConcurrency, pending.length);
      await Future.wait([
        for (var i = start; i < end; i++)
          _downloadImage(
            remote: remote,
            codec: codec,
            logical: pending[i],
            imageMap: imageMap,
            counters: counters,
          ),
      ]);
    }
  }

  /// 下载单张缺失图片
  Future<void> _downloadImage({
    required IncRemoteStore remote,
    required IncRowCodec codec,
    required String logical,
    required Map<String, String> imageMap,
    required _Counters counters,
  }) async {
    final file = File(codec.localPathOf(logical));
    if (await file.exists()) return;
    final hash = imageMap[logical];
    if (hash == null) return;
    final bytes = await remote.getBlob(hash);
    if (bytes == null) {
      // 计入失败：由调用方决定不推进水位/已应用集合，下次同步重试
      counters.failedImages++;
      debugPrint('[Inc2] 图片拉取失败: $logical ($hash)');
      return;
    }
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes);
    counters.downImages++;
  }

  // ── 推送 ────────────────────────────────────────────

  /// 历史上使用过软删的子表，查询推送时需排除残留的 is_deleted=1 行，
  /// 否则已删海报/截图会被整组打包在他端复活、图片文件永久残留
  static String? _softDeleteGroupWhere(String table) {
    return const {
      'movie_episodes',
      'book_chapters',
      'game_levels',
      'movie_posters',
      'game_screenshots',
    }.contains(table)
        ? 'is_deleted = 0'
        : null;
  }

  Future<void> _push({
    required IncRemoteStore remote,
    required IncRowCodec codec,
    required String clientId,
    required Set<String> localWins,
    required _Counters counters,
    required Set<String> appliedDeltas,
  }) async {
    final syncStart = DateTime.now().toUtc().toIso8601String();
    final after = await _meta.get(SyncMetaStore.pushAfter);
    final afterTs = after == null ? null : DateTime.tryParse(after);

    // Dart 侧时间戳过滤：历史数据里本地时间与 UTC 两种格式混存，
    // SQL 字符串比较在非零时区下会误判，统一解析成 DateTime 再比
    bool changedAfter(String? tsStr) {
      if (afterTs == null) return true;
      final ts = tsStr == null ? null : DateTime.tryParse(tsStr);
      if (ts == null) return true; // 无法解析：宁可多推，不可漏推
      return ts.isAfter(afterTs);
    }

    // 1) 水位之后变更的行
    final selected = <String, Map<String, dynamic>>{};
    final db = await DatabaseHelper.instance.database;
    for (final spec in IncEntities.entities) {
      final rows = await db.query(spec.table);
      for (final r in rows) {
        if (changedAfter(r[spec.tsColumn] as String?)) {
          selected['${spec.table}|${r['id']}'] = r;
        }
      }
    }

    // 2) 拉取合并中本地胜出的行
    for (final key in localWins) {
      if (selected.containsKey(key)) continue;
      final parts = key.split('|');
      final rows =
          await db.query(parts[0], where: 'id = ?', whereArgs: [parts[1]]);
      if (rows.isNotEmpty) selected[key] = rows.first;
    }

    // 3) 待推送墓碑
    final tombRows = await SyncTombstones.takePending(_channel);

    // 4) 子组新增（父行本身未变）
    final groupOnly = <String, Set<String>>{}; // groupTable → parentIds
    for (final gspec in IncEntities.groups) {
      final tsCol = gspec.tsColumn;
      if (tsCol == null) continue;
      // 分集/章节/关卡历史上可能残留 is_deleted=1 的行（旧版软删），不得推送
      final softWhere = _softDeleteGroupWhere(gspec.table);
      final rows = await db.query(gspec.table, where: softWhere);
      for (final r in rows) {
        if (changedAfter(r[tsCol] as String?)) {
          groupOnly
              .putIfAbsent(gspec.table, () => {})
              .add(r[gspec.parentColumn] as String);
        }
      }
    }

    // 5) 构建 ops + 上传图片
    final ops = <DeltaOp>[];
    final newImageMap = <String, String>{};
    final pendingImages = <String>{};

    Future<Map<String, List<Map<String, dynamic>>>> loadGroups(
        String parentId, IncEntitySpec spec) async {
      final result = <String, List<Map<String, dynamic>>>{};
      for (final groupKey in spec.groups.keys) {
        final gspec = IncEntities.groupSpecOf(groupKey)!;
        final softWhere = _softDeleteGroupWhere(groupKey);
        final where = softWhere == null
            ? '${gspec.parentColumn} = ?'
            : '${gspec.parentColumn} = ? AND $softWhere';
        final rows =
            await db.query(groupKey, where: where, whereArgs: [parentId]);
        result[groupKey] = rows;
        for (final r in rows) {
          final imgCol = groupKey == 'movie_posters'
              ? 'poster_path'
              : groupKey == 'game_screenshots'
                  ? 'screenshot_path'
                  : null;
          final abs = imgCol == null ? null : r[imgCol] as String?;
          if (abs != null && abs.isNotEmpty) {
            pendingImages.add(IncRowCodec.toLogical(abs));
          }
          // JSON 列表图片列（分集/章节/关卡）
          final jsonCol = gspec.imageJsonColumn;
          if (jsonCol != null) {
            pendingImages.addAll(
              codec.logicalFromJsonList(r[jsonCol] as String?),
            );
          }
        }
      }
      return result;
    }

    for (final entry in selected.entries) {
      final parts = entry.key.split('|');
      final spec = IncEntities.specOf(parts[0])!;
      final row = entry.value;
      final groups = await loadGroups(row['id'] as String, spec);
      pendingImages.addAll(codec.referencedLogical(row, spec));
      ops.add(DeltaOp(
        table: spec.table,
        id: row['id'] as String,
        ts: row[spec.tsColumn] as String,
        deleted: false,
        row: row,
        groups: groups.isEmpty ? null : groups,
      ));
      counters.upRecords++;
    }

    // group-only ops
    for (final entry in groupOnly.entries) {
      final gspec = IncEntities.groupSpecOf(entry.key)!;
      for (final parentId in entry.value) {
        final key = '${gspec.parentTable}|$parentId';
        if (selected.containsKey(key)) continue;
        final groups =
            await loadGroups(parentId, IncEntities.specOf(gspec.parentTable)!);
        final parentRows = await db
            .query(gspec.parentTable, where: 'id = ?', whereArgs: [parentId]);
        if (parentRows.isEmpty) continue;
        // ts 取子组最新变更时间，避免与父行时间戳相同导致 LWW 漏更新
        var latestTs = parentRows
            .first[IncEntities.specOf(gspec.parentTable)!.tsColumn] as String;
        final tsCol = gspec.tsColumn;
        if (tsCol != null) {
          for (final list in groups.values) {
            for (final r in list) {
              final v = r[tsCol];
              if (v is String && v.compareTo(latestTs) > 0) latestTs = v;
            }
          }
        }
        ops.add(DeltaOp(
          table: gspec.parentTable,
          id: parentId,
          ts: latestTs,
          deleted: false,
          row: null,
          groups: groups,
        ));
      }
    }

    // 墓碑 ops
    for (final t in tombRows) {
      ops.add(DeltaOp(
        table: t['entity_type'] as String,
        id: t['entity_id'] as String,
        ts: t['deleted_at'] as String,
        deleted: true,
      ));
    }

    if (ops.isEmpty) return;

    // 图片网络操作采用小规模并发，避免逐张等待 WebDAV 往返。
    await _pushImages(
      remote: remote,
      codec: codec,
      logicals: pendingImages,
      newImageMap: newImageMap,
      counters: counters,
    );

    // 6) 分批写 delta（UUID 文件名，无序号）
    const batchSize = 200;
    final uploadedNames = <String>[];
    for (var i = 0; i < ops.length; i += batchSize) {
      final slice = ops.sublist(i, min(i + batchSize, ops.length));
      final name = '${const Uuid().v4()}.json';
      final delta = DeltaFile(
        clientId: clientId,
        createdAt: DateTime.now().toUtc().toIso8601String(),
        ops: slice,
        // 图片映射只随第一个 delta 携带
        images: i == 0 ? newImageMap : {},
      );
      final ok = await remote.putDelta(name, delta);
      if (!ok) throw Exception('delta 上传失败'.tr);
      uploadedNames.add(name);
    }

    // 7) 收尾
    await SyncTombstones.markPushed(_channel, tombRows);
    await _meta.set(SyncMetaStore.pushAfter, syncStart);
    final imageMap = await _meta.getImageMap();
    imageMap.addAll(newImageMap);
    await _meta.setImageMap(imageMap);
    // 自己的新 delta 直接记入已应用，避免下次拉取时重复下载
    appliedDeltas.addAll(uploadedNames);
    await _meta.setAppliedDeltas(appliedDeltas);
  }

  Future<void> _pushImages({
    required IncRemoteStore remote,
    required IncRowCodec codec,
    required Set<String> logicals,
    required Map<String, String> newImageMap,
    required _Counters counters,
  }) async {
    final pending = logicals.toList();
    for (var start = 0; start < pending.length; start += _blobConcurrency) {
      final end = min(start + _blobConcurrency, pending.length);
      await Future.wait([
        for (var i = start; i < end; i++)
          _pushImage(
            remote: remote,
            codec: codec,
            logical: pending[i],
            newImageMap: newImageMap,
            counters: counters,
          ),
      ]);
    }
  }

  /// 推送单张图片（blob 已存在计入去重）
  Future<void> _pushImage({
    required IncRemoteStore remote,
    required IncRowCodec codec,
    required String logical,
    required Map<String, String> newImageMap,
    required _Counters counters,
  }) async {
    final file = File(codec.localPathOf(logical));
    if (!await file.exists()) return;
    final bytes = await file.readAsBytes();
    final hash = sha256.convert(bytes).toString();

    if (await remote.blobExists(hash)) {
      counters.dedupImages++;
    } else {
      final ok = await remote.uploadBlob(hash, bytes);
      // 上传失败必须中止推送：否则 delta 会引用远端不存在的 blob，
      // 且推送水位推进后本地不再重发，其他设备永远拿不到这张图
      if (!ok) throw Exception('图片上传失败'.tr);
      counters.upImages++;
    }
    newImageMap[logical] = hash;
  }

  // ── 压实 ────────────────────────────────────────────

  /// sync_tombstones 行 → manifest 墓碑条目
  static TombstoneEntry _tombEntryFromRow(Map<String, dynamic> r) =>
      TombstoneEntry(
        table: r['entity_type'] as String,
        id: r['entity_id'] as String,
        ts: r['deleted_at'] as String,
        clientId: r['client_id'] as String,
      );

  Future<void> _deleteDeltas(
    IncRemoteStore remote,
    List<String> names,
  ) async {
    for (var start = 0; start < names.length; start += _blobConcurrency) {
      final end = min(start + _blobConcurrency, names.length);
      await Future.wait([
        for (var i = start; i < end; i++) remote.deleteDelta(names[i]),
      ]);
    }
  }

  Future<void> _compact({
    required IncRemoteStore remote,
    required IncRowCodec codec,
    required String clientId,
    required List<String> deltaNames,
  }) async {
    final imageMap = await _meta.getImageMap();
    final currentVersion =
        await _meta.getInt(SyncMetaStore.manifestVersion) ?? 1;
    final newVersion = currentVersion + 1;

    // 墓碑随 manifest 携带：合并上一版 manifest 与本地墓碑。
    // 被折叠的删除 delta 即将被删除，墓碑是删除信息唯一的载体
    final prev = await remote.getManifest();
    final tombRows = await SyncTombstones.all(_channel);
    final merged = <String, TombstoneEntry>{
      for (final t in prev?.tombstones ?? const <TombstoneEntry>[])
        '${t.table}|${t.id}': t,
    };
    for (final r in tombRows) {
      final e = _tombEntryFromRow(r);
      merged['${e.table}|${e.id}'] = e;
    }

    final manifest = await IncManifestBuilder.buildFromLocal(
      remote: remote,
      codec: codec,
      version: newVersion,
      clientId: clientId,
      foldedDeltas: deltaNames,
      imageMap: imageMap,
      tombstones: merged.values.toList(),
    );

    if (!await remote.putManifest(manifest)) return;

    // 校验：若版本已不是我们的版本，说明有其他客户端同时压实，放弃删除
    final back = await remote.getManifest();
    if (back == null || back.version != newVersion) {
      debugPrint('[Inc2] compaction 冲突，跳过 delta 删除');
      return;
    }

    // 墓碑已嵌入新 manifest，本地记录可清除
    await SyncTombstones.clearEmbedded(_channel, tombRows);

    await _deleteDeltas(remote, deltaNames);

    await _meta.set(SyncMetaStore.manifestVersion, '$newVersion');
    final seen = await _meta.getSeenChunks();
    for (final list in manifest.chunks.values) {
      for (final c in list) {
        seen.add(c.hash);
      }
    }
    await _meta.setSeenChunks(seen);
    // 被折叠的 delta 已从远程删除，本地已应用集合同步清理
    final applied = await _meta.getAppliedDeltas();
    applied.removeAll(deltaNames);
    await _meta.setAppliedDeltas(applied);
    debugPrint(
        '[Inc2] compaction 完成 -> v$newVersion, 折叠 ${deltaNames.length} 个 delta');
  }
}
