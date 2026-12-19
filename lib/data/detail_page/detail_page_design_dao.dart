import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../../models/data_models.dart';
import '../../services/cloud/cloud_domain_data_service.dart';
import '../../utils/user_prefs.dart';
import '../database_helper.dart';
import 'detail_page_activation_normalizer.dart';

/// 自定义详情页方案数据访问对象。
///
/// [UserPrefs.cloudAnyMediaMode] 为 true 时复用 domain-entities 通用路由。
class DetailPageDesignDao {
  static const _resource = 'detail_page_designs';

  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final CloudDomainDataService _cloud = CloudDomainDataService.instance;

  bool get _cloudMode => UserPrefs().cloudAnyMediaMode;

  Future<T> _wrap<T>(String op, Future<T> Function() fn) async {
    try {
      return await fn();
    } catch (e) {
      debugPrint('[DetailPageDesignDao] $op error: $e');
      rethrow;
    }
  }

  void _validateMediaType(String mediaType) {
    if (!DetailPageMediaType.isSupported(mediaType)) {
      throw ArgumentError.value(
          mediaType, 'mediaType', 'Unsupported media type');
    }
  }

  static int _activeOrder(DetailPageDesign a, DetailPageDesign b) {
    final byTime = b.updatedAt.compareTo(a.updatedAt);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  }

  static String _nextCloudTimestamp(Iterable<DetailPageDesign> designs) {
    var latest = DateTime.now().toUtc();
    for (final design in designs) {
      final value = design.updatedAt.toUtc();
      if (value.isAfter(latest)) latest = value;
    }
    return latest.add(const Duration(microseconds: 1)).toIso8601String();
  }

  Future<List<DetailPageDesign>> _cloudDesigns(String mediaType) async {
    final rows =
        await _cloud.listEntities(_resource, DetailPageDesign.fromJson);
    final designs = rows.where((d) => d.mediaType == mediaType).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (designs.isEmpty) return designs;

    final active = designs.where((d) => d.isActive).toList()
      ..sort(_activeOrder);
    if (active.length <= 1) return designs;
    final winner = active.first;
    final repairTimestamp = _nextCloudTimestamp(designs);
    for (var index = 0; index < designs.length; index++) {
      final design = designs[index];
      final shouldBeActive = design.id == winner.id;
      if (design.isActive == shouldBeActive) continue;
      await _cloud.updateEntity(_resource, design.id, {
        'is_active': shouldBeActive ? 1 : 0,
        'updated_at': repairTimestamp,
      });
      designs[index] = design.copyWith(
        isActive: shouldBeActive,
        updatedAt: DateTime.parse(repairTimestamp),
      );
    }
    return designs;
  }

  Future<List<DetailPageDesign>> getDesignsForType(String mediaType) =>
      _wrap('getDesignsForType', () async {
        _validateMediaType(mediaType);
        if (_cloudMode) return _cloudDesigns(mediaType);
        final db = await _dbHelper.database;
        await db.transaction((txn) => DetailPageActivationNormalizer.normalize(
            txn,
            mediaType: mediaType));
        final rows = await db.query(
          _resource,
          where: 'media_type = ? AND is_deleted = 0',
          whereArgs: [mediaType],
          orderBy: 'created_at ASC',
        );
        return rows.map(DetailPageDesign.fromJson).toList();
      });

  Future<DetailPageDesign?> getActiveDesign(String mediaType) =>
      _wrap('getActiveDesign', () async {
        _validateMediaType(mediaType);
        if (_cloudMode) {
          final active = (await _cloudDesigns(mediaType))
              .where((d) => d.isActive)
              .toList()
            ..sort(_activeOrder);
          return active.isEmpty ? null : active.first;
        }
        final db = await _dbHelper.database;
        await db.transaction((txn) => DetailPageActivationNormalizer.normalize(
            txn,
            mediaType: mediaType));
        final rows = await db.query(
          _resource,
          where: 'media_type = ? AND is_active = 1 AND is_deleted = 0',
          whereArgs: [mediaType],
          orderBy: 'updated_at DESC, id ASC',
          limit: 1,
        );
        return rows.isEmpty ? null : DetailPageDesign.fromJson(rows.first);
      });

  /// 新建方案。某类型首套未删除方案自动激活。
  Future<int> createDesign(DetailPageDesign design) =>
      _wrap('createDesign', () async {
        _validateMediaType(design.mediaType);
        if (_cloudMode) {
          final isFirst = (await _cloudDesigns(design.mediaType)).isEmpty;
          await _cloud.createEntity(
            _resource,
            design.copyWith(isActive: isFirst, isDeleted: false).toJson(),
          );
          return 1;
        }
        final db = await _dbHelper.database;
        return db.transaction((txn) async {
          final countRows = await txn.rawQuery(
            'SELECT COUNT(*) AS count FROM $_resource '
            'WHERE media_type = ? AND is_deleted = 0',
            [design.mediaType],
          );
          final isFirst = Sqflite.firstIntValue(countRows) == 0;
          return txn.insert(
            _resource,
            design.copyWith(isActive: isFirst, isDeleted: false).toJson(),
          );
        });
      });

  /// 更新名称、模块配置及方案级布局/主题；激活、删除状态及媒体类型不能由普通更新改变。
  Future<int> updateDesign(DetailPageDesign design) =>
      _wrap('updateDesign', () async {
        _validateMediaType(design.mediaType);
        if (_cloudMode) {
          final currentMap = await _cloud.getEntity(_resource, design.id);
          if (currentMap == null) return 0;
          final current = DetailPageDesign.fromJson(currentMap);
          if (current.isDeleted) return 0;
          if (current.mediaType != design.mediaType) {
            throw ArgumentError.value(design.mediaType, 'mediaType',
                'Design does not belong to this media type');
          }
          final values = design.toJson();
          await _cloud.updateEntity(_resource, design.id, {
            'name': values['name'],
            'modules_json': values['modules_json'],
            'content_layout': values['content_layout'],
            'theme': values['theme'],
            'updated_at': _nextTimestamp(current.updatedAt),
          });
          return 1;
        }
        final db = await _dbHelper.database;
        return db.transaction((txn) async {
          final rows = await txn.query(
            _resource,
            columns: ['media_type', 'updated_at'],
            where: 'id = ? AND is_deleted = 0',
            whereArgs: [design.id],
            limit: 1,
          );
          if (rows.isEmpty) return 0;
          if (rows.first['media_type'] != design.mediaType) {
            throw ArgumentError.value(design.mediaType, 'mediaType',
                'Design does not belong to this media type');
          }
          final values = design.toJson();
          final previous = DateTime.parse(rows.first['updated_at'] as String);
          return txn.update(
            _resource,
            {
              'name': values['name'],
              'modules_json': values['modules_json'],
              'content_layout': values['content_layout'],
              'theme': values['theme'],
              'updated_at': _nextTimestamp(previous),
            },
            where: 'id = ? AND is_deleted = 0',
            whereArgs: [design.id],
          );
        });
      });

  static String _nextTimestamp(DateTime previous) {
    var now = DateTime.now().toUtc();
    final utcPrevious = previous.toUtc();
    if (!now.isAfter(utcPrevious)) {
      now = utcPrevious.add(const Duration(microseconds: 1));
    }
    return now.toIso8601String();
  }

  /// 停用同类型的自定义方案，回退到旧版详情页样式。方案本身保留。
  Future<void> clearActiveDesign(String mediaType) =>
      _wrap('clearActiveDesign', () async {
        _validateMediaType(mediaType);
        if (_cloudMode) {
          final designs = await _cloudDesigns(mediaType);
          final active = designs.where((design) => design.isActive).toList();
          if (active.isEmpty) return;
          final timestamp = _nextCloudTimestamp(designs);
          for (final design in active) {
            await _cloud.updateEntity(_resource, design.id, {
              'is_active': 0,
              'updated_at': timestamp,
            });
          }
          return;
        }
        final db = await _dbHelper.database;
        await db.transaction((txn) async {
          final active = await txn.query(
            _resource,
            columns: ['id'],
            where: 'media_type = ? AND is_active = 1 AND is_deleted = 0',
            whereArgs: [mediaType],
          );
          if (active.isEmpty) return;
          final timestamp = await DetailPageActivationNormalizer.nextTimestamp(
              txn, mediaType);
          await txn.update(
            _resource,
            {'is_active': 0, 'updated_at': timestamp},
            where: 'media_type = ? AND is_active = 1 AND is_deleted = 0',
            whereArgs: [mediaType],
          );
        });
      });

  /// 切换同类型的激活方案。
  Future<void> setActiveDesign(String mediaType, String designId) =>
      _wrap('setActiveDesign', () async {
        _validateMediaType(mediaType);
        if (_cloudMode) {
          final designs = await _cloudDesigns(mediaType);
          DetailPageDesign? target;
          for (final design in designs) {
            if (design.id == designId) target = design;
          }
          if (target == null) {
            final raw = await _cloud.getEntity(_resource, designId);
            if (raw == null || DetailPageDesign.fromJson(raw).isDeleted) {
              throw StateError('Detail page design not found: $designId');
            }
            throw ArgumentError.value(
                designId, 'designId', 'Design does not belong to $mediaType');
          }
          final loserTimestamp = _nextCloudTimestamp(designs);
          final activeTimestamp = DateTime.parse(loserTimestamp)
              .toUtc()
              .add(const Duration(microseconds: 1))
              .toIso8601String();
          // 激活目标优先；即使后续请求中断，服务端归一化也能确定收敛。
          await _cloud.updateEntity(_resource, designId,
              {'is_active': 1, 'updated_at': activeTimestamp});
          for (final design in designs) {
            if (design.id != designId && design.isActive) {
              await _cloud.updateEntity(_resource, design.id,
                  {'is_active': 0, 'updated_at': loserTimestamp});
            }
          }
          return;
        }
        final db = await _dbHelper.database;
        await db.transaction((txn) async {
          final target = await txn.query(
            _resource,
            columns: ['media_type', 'updated_at'],
            where: 'id = ? AND is_deleted = 0',
            whereArgs: [designId],
            limit: 1,
          );
          if (target.isEmpty) {
            throw StateError('Detail page design not found: $designId');
          }
          if (target.first['media_type'] != mediaType) {
            throw ArgumentError.value(
                designId, 'designId', 'Design does not belong to $mediaType');
          }
          final loserTimestamp =
              await DetailPageActivationNormalizer.nextTimestamp(
                  txn, mediaType);
          final activeTimestamp = DateTime.parse(loserTimestamp)
              .toUtc()
              .add(const Duration(microseconds: 1))
              .toIso8601String();
          await txn.update(
              _resource, {'is_active': 0, 'updated_at': loserTimestamp},
              where: 'media_type = ? AND is_active = 1 AND is_deleted = 0',
              whereArgs: [mediaType]);
          await txn.update(
              _resource, {'is_active': 1, 'updated_at': activeTimestamp},
              where: 'id = ? AND media_type = ? AND is_deleted = 0',
              whereArgs: [designId, mediaType]);
        });
      });

  /// 软删除非激活方案；激活方案必须先切换到同类另一套。
  Future<void> deleteDesign(String mediaType, String designId) =>
      _wrap('deleteDesign', () async {
        _validateMediaType(mediaType);
        if (_cloudMode) {
          final raw = await _cloud.getEntity(_resource, designId);
          if (raw == null || DetailPageDesign.fromJson(raw).isDeleted) {
            throw StateError('Detail page design not found: $designId');
          }
          final design = DetailPageDesign.fromJson(raw);
          if (design.mediaType != mediaType) {
            throw ArgumentError.value(
                designId, 'designId', 'Design does not belong to $mediaType');
          }
          if (design.isActive) {
            throw StateError(
                'Activate another $mediaType design before deleting this one');
          }
          await _cloud.updateEntity(_resource, designId, {
            'is_deleted': 1,
            'is_active': 0,
            'updated_at': _nextTimestamp(design.updatedAt),
          });
          return;
        }
        final db = await _dbHelper.database;
        await db.transaction((txn) async {
          final rows = await txn.query(_resource,
              columns: ['media_type', 'is_active'],
              where: 'id = ? AND is_deleted = 0',
              whereArgs: [designId],
              limit: 1);
          if (rows.isEmpty) {
            throw StateError('Detail page design not found: $designId');
          }
          if (rows.first['media_type'] != mediaType) {
            throw ArgumentError.value(
                designId, 'designId', 'Design does not belong to $mediaType');
          }
          if (rows.first['is_active'] == 1) {
            throw StateError(
                'Activate another $mediaType design before deleting this one');
          }
          await txn.update(
            _resource,
            {
              'is_deleted': 1,
              'is_active': 0,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            },
            where: 'id = ? AND media_type = ? AND is_deleted = 0',
            whereArgs: [designId, mediaType],
          );
        });
      });
}
