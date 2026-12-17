import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../../models/data_models.dart';
import '../../services/cloud/cloud_domain_data_service.dart';
import '../../utils/user_prefs.dart';
import '../database_helper.dart';

/// 自定义模块设计表数据访问对象
///
/// [UserPrefs.cloudAnyMediaMode] 为 true 时走云端 domain-entities 通用路由，
/// 方法签名与本地模式保持一致。
class CustomModuleDesignDao {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;
  final CloudDomainDataService _cloud = CloudDomainDataService.instance;

  bool get _cloudMode => UserPrefs().cloudAnyMediaMode;

  Future<T> _wrap<T>(String op, Future<T> Function() fn) async {
    try {
      return await fn();
    } catch (e) {
      debugPrint('[CustomModuleDesignDao] $op error: $e');
      rethrow;
    }
  }

  /// 某模块的全部设计（未删除，按创建时间）
  Future<List<CustomModuleDesign>> getDesignsForModule(String moduleId) => _wrap('getDesignsForModule', () async {
    if (_cloudMode) {
      final rows = await _cloud.listEntities('custom_module_designs', CustomModuleDesign.fromJson);
      final list = rows.where((d) => d.moduleId == moduleId).toList();
      list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      return list;
    }
    final db = await _dbHelper.database;
    final maps = await db.query(
      'custom_module_designs',
      where: 'module_id = ? AND is_deleted = ?',
      whereArgs: [moduleId, 0],
      orderBy: 'created_at ASC',
    );
    return maps.map((m) => CustomModuleDesign.fromJson(m)).toList();
  });

  Future<CustomModuleDesign?> getDesignById(String id) => _wrap('getDesignById', () async {
    if (_cloudMode) {
      final map = await _cloud.getEntity('custom_module_designs', id);
      if (map == null) return null;
      final design = CustomModuleDesign.fromJson(map);
      return design.isDeleted ? null : design;
    }
    final db = await _dbHelper.database;
    final maps = await db.query(
      'custom_module_designs',
      where: 'id = ? AND is_deleted = ?',
      whereArgs: [id, 0],
    );
    if (maps.isEmpty) return null;
    return CustomModuleDesign.fromJson(maps.first);
  });

  /// 模块当前激活的设计（无激活时返回 null）
  Future<CustomModuleDesign?> getActiveDesign(String moduleId) => _wrap('getActiveDesign', () async {
    if (_cloudMode) {
      final rows = await _cloud.listEntities('custom_module_designs', CustomModuleDesign.fromJson);
      final list = rows.where((d) => d.moduleId == moduleId && d.isActive).toList();
      return list.isEmpty ? null : list.first;
    }
    final db = await _dbHelper.database;
    final maps = await db.query(
      'custom_module_designs',
      where: 'module_id = ? AND is_active = 1 AND is_deleted = ?',
      whereArgs: [moduleId, 0],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return CustomModuleDesign.fromJson(maps.first);
  });

  Future<int> insertDesign(CustomModuleDesign design) => _wrap('insertDesign', () async {
    if (_cloudMode) {
      await _cloud.createEntity('custom_module_designs', design.toJson());
      return 1;
    }
    final db = await _dbHelper.database;
    return await db.insert('custom_module_designs', design.toJson());
  });

  Future<int> updateDesign(CustomModuleDesign design) => _wrap('updateDesign', () async {
    if (_cloudMode) {
      await _cloud.updateEntity('custom_module_designs', design.id, design.toJson());
      return 1;
    }
    final db = await _dbHelper.database;
    return await db.update(
      'custom_module_designs',
      design.toJson(),
      where: 'id = ?',
      whereArgs: [design.id],
    );
  });

  /// 切换激活设计：清掉同模块其他设计的激活标记，并同步模块表 active_design_id
  Future<void> setActiveDesign(String moduleId, String designId) => _wrap('setActiveDesign', () async {
    if (_cloudMode) {
      final now = DateTime.now().toUtc().toIso8601String();
      final rows = await _cloud.listEntities('custom_module_designs', CustomModuleDesign.fromJson);
      for (final d in rows.where((d) => d.moduleId == moduleId)) {
        await _cloud.updateEntity('custom_module_designs', d.id, {
          'is_active': d.id == designId ? 1 : 0,
          'updated_at': now,
        });
      }
      await _cloud.updateEntity('custom_modules', moduleId, {
        'active_design_id': designId,
        'updated_at': now,
      });
      return;
    }
    final db = await _dbHelper.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      await txn.update('custom_module_designs', {'is_active': 0, 'updated_at': now},
          where: 'module_id = ?', whereArgs: [moduleId]);
      await txn.update('custom_module_designs', {'is_active': 1, 'updated_at': now},
          where: 'id = ?', whereArgs: [designId]);
      await txn.update('custom_modules', {'active_design_id': designId, 'updated_at': now},
          where: 'id = ?', whereArgs: [moduleId]);
    });
  });

  /// 软删除设计；若删的是激活设计，清除模块表 active_design_id
  Future<void> deleteDesign(String moduleId, String designId) => _wrap('deleteDesign', () async {
    if (_cloudMode) {
      final now = DateTime.now().toUtc().toIso8601String();
      await _cloud.updateEntity('custom_module_designs', designId, {
        'is_deleted': 1,
        'is_active': 0,
        'updated_at': now,
      });
      final moduleMap = await _cloud.getEntity('custom_modules', moduleId);
      if (moduleMap != null && moduleMap['active_design_id'] == designId) {
        await _cloud.updateEntity('custom_modules', moduleId, {
          'active_design_id': null,
          'updated_at': now,
        });
      }
      return;
    }
    final db = await _dbHelper.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      await txn.update('custom_module_designs', {'is_deleted': 1, 'is_active': 0, 'updated_at': now},
          where: 'id = ?', whereArgs: [designId]);
      await txn.update('custom_modules', {'active_design_id': null, 'updated_at': now},
          where: 'id = ? AND active_design_id = ?', whereArgs: [moduleId, designId]);
    });
  });

  Future<List<CustomModuleDesign>> getDeletedDesigns() => _wrap('getDeletedDesigns', () async {
    if (_cloudMode) {
      final rows = await _cloud.deletedEntities('custom_module_designs', CustomModuleDesign.fromJson);
      rows.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return rows;
    }
    final db = await _dbHelper.database;
    final maps = await db.query('custom_module_designs', where: 'is_deleted = 1', orderBy: 'updated_at DESC');
    return maps.map(CustomModuleDesign.fromJson).toList();
  });

  Future<List<CustomModuleDesign>> getDesignsRawForModule(String moduleId) => _wrap('getDesignsRawForModule', () async {
    if (_cloudMode) {
      final rows = <CustomModuleDesign>[
        ...await _cloud.listEntities('custom_module_designs', CustomModuleDesign.fromJson),
        ...await _cloud.deletedEntities('custom_module_designs', CustomModuleDesign.fromJson),
      ];
      return rows.where((d) => d.moduleId == moduleId).toList();
    }
    final db = await _dbHelper.database;
    final maps = await db.query('custom_module_designs', where: 'module_id = ?', whereArgs: [moduleId]);
    return maps.map(CustomModuleDesign.fromJson).toList();
  });

  Future<CustomModuleDesign?> getDesignRaw(String id) => _wrap('getDesignRaw', () async {
    if (_cloudMode) {
      final map = await _cloud.getEntity('custom_module_designs', id);
      return map == null ? null : CustomModuleDesign.fromJson(map);
    }
    final db = await _dbHelper.database;
    final maps = await db.query('custom_module_designs', where: 'id = ?', whereArgs: [id], limit: 1);
    return maps.isEmpty ? null : CustomModuleDesign.fromJson(maps.first);
  });

  Future<void> restoreDesign(String id) => _wrap('restoreDesign', () async {
    final design = await getDesignRaw(id);
    if (design == null) return;
    final now = DateTime.now().toUtc().toIso8601String();
    if (_cloudMode) {
      await _cloud.restoreEntity('custom_module_designs', id);
      final module = await _cloud.getEntity('custom_modules', design.moduleId);
      if (module != null && module['active_design_id'] == null) {
        await setActiveDesign(design.moduleId, id);
      }
      return;
    }
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await txn.update('custom_module_designs', {'is_deleted': 0, 'updated_at': now}, where: 'id = ?', whereArgs: [id]);
      final modules = await txn.query('custom_modules', columns: ['active_design_id'],
          where: 'id = ? AND is_deleted = 0', whereArgs: [design.moduleId], limit: 1);
      if (modules.isNotEmpty && modules.first['active_design_id'] == null) {
        await txn.update('custom_module_designs', {'is_active': 1}, where: 'id = ?', whereArgs: [id]);
        await txn.update('custom_modules', {'active_design_id': id, 'updated_at': now},
            where: 'id = ?', whereArgs: [design.moduleId]);
      }
    });
  });

  Future<int> permanentDeleteDesign(String id, {DatabaseExecutor? txn}) => _wrap('permanentDeleteDesign', () async {
    if (_cloudMode) {
      final design = await getDesignRaw(id);
      if (design != null) {
        final module = await _cloud.getEntity('custom_modules', design.moduleId);
        if (module != null && module['active_design_id'] == id) {
          await _cloud.updateEntity('custom_modules', design.moduleId, {
            'active_design_id': null,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          });
        }
      }
      await _cloud.permanentDeleteEntity('custom_module_designs', id);
      return 1;
    }
    final db = txn ?? await _dbHelper.database;
    final maps = await db.query('custom_module_designs', where: 'id = ?', whereArgs: [id], limit: 1);
    final design = maps.isEmpty ? null : CustomModuleDesign.fromJson(maps.first);
    if (design != null) {
      await db.update('custom_modules', {'active_design_id': null},
          where: 'id = ? AND active_design_id = ?', whereArgs: [design.moduleId, id]);
    }
    return db.delete('custom_module_designs', where: 'id = ?', whereArgs: [id]);
  });
}
