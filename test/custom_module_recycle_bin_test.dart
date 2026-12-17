import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/custom_module/custom_module_dao.dart';
import 'package:mooknote/data/custom_module/custom_module_design_dao.dart';
import 'package:mooknote/data/custom_module/custom_module_item_dao.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/models/data_models.dart';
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
  final moduleDao = CustomModuleDao();
  final designDao = CustomModuleDesignDao();
  final itemDao = CustomModuleItemDao();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('mooknote-custom-recycle-test-');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(tempDir.path);
    await DatabaseHelper.instance.database;
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPathProvider;
    await tempDir.delete(recursive: true);
  });

  test('restoring a category restores only descendants deleted with it', () async {
    final old = DateTime.utc(2026, 1, 1);
    final now = DateTime.utc(2026, 1, 2);
    final db = await DatabaseHelper.instance.database;
    final module = CustomModule(
      id: 'module-cascade',
      name: '追剧',
      activeDesignId: 'design-active',
      createdAt: now,
      updatedAt: now,
    );
    await moduleDao.insertModule(module);
    await designDao.insertDesign(CustomModuleDesign(
      id: 'design-active',
      moduleId: module.id,
      name: '当前表单',
      isActive: true,
      createdAt: now,
      updatedAt: now,
    ));
    await designDao.insertDesign(CustomModuleDesign(
      id: 'design-previously-deleted',
      moduleId: module.id,
      name: '之前删除的表单',
      createdAt: old,
      updatedAt: old,
      isDeleted: true,
    ));
    await itemDao.insertItem(CustomModuleItem(
      id: 'item-active',
      moduleId: module.id,
      title: '正常条目',
      createdAt: now,
      updatedAt: now,
    ));
    await itemDao.insertItem(CustomModuleItem(
      id: 'item-previously-deleted',
      moduleId: module.id,
      title: '之前删除的条目',
      createdAt: old,
      updatedAt: old,
      isDeleted: true,
    ));

    await moduleDao.deleteModule(module.id);
    expect((await moduleDao.getDeletedModules()).map((m) => m.id), contains(module.id));

    final deletedAt = (await moduleDao.getModuleRaw(module.id))!.updatedAt.toUtc().toIso8601String();
    expect((await db.query('custom_module_designs', where: 'id = ?', whereArgs: ['design-active'])).single['updated_at'], deletedAt);
    expect((await db.query('custom_module_items', where: 'id = ?', whereArgs: ['item-active'])).single['updated_at'], deletedAt);

    await moduleDao.restoreModule(module.id);

    expect((await moduleDao.getModuleById(module.id))?.id, module.id);
    expect((await designDao.getDesignById('design-active'))?.isActive, isTrue);
    expect((await itemDao.getItemById('item-active'))?.title, '正常条目');
    expect(await designDao.getDesignById('design-previously-deleted'), isNull);
    expect(await itemDao.getItemById('item-previously-deleted'), isNull);
  });

  test('deleted form designs can be restored without losing module items', () async {
    final now = DateTime.utc(2026, 2, 1);
    final module = CustomModule(
      id: 'module-design',
      name: '播客',
      activeDesignId: 'design-recycle',
      createdAt: now,
      updatedAt: now,
    );
    await moduleDao.insertModule(module);
    await designDao.insertDesign(CustomModuleDesign(
      id: 'design-recycle',
      moduleId: module.id,
      name: '默认表单',
      isActive: true,
      createdAt: now,
      updatedAt: now,
    ));
    await itemDao.insertItem(CustomModuleItem(
      id: 'item-kept',
      moduleId: module.id,
      title: '保留的条目',
      createdAt: now,
      updatedAt: now,
    ));

    await designDao.deleteDesign(module.id, 'design-recycle');
    expect((await designDao.getDeletedDesigns()).map((d) => d.id), contains('design-recycle'));
    expect((await itemDao.getItemById('item-kept'))?.title, '保留的条目');

    await designDao.restoreDesign('design-recycle');
    expect((await designDao.getActiveDesign(module.id))?.id, 'design-recycle');
  });

  test('permanently deleting a category removes all descendants', () async {
    final now = DateTime.utc(2026, 3, 1);
    const moduleId = 'module-permanent';
    await moduleDao.insertModule(CustomModule(
      id: moduleId,
      name: '待彻底删除',
      createdAt: now,
      updatedAt: now,
    ));
    await designDao.insertDesign(CustomModuleDesign(
      id: 'design-permanent',
      moduleId: moduleId,
      name: '表单',
      createdAt: now,
      updatedAt: now,
    ));
    await itemDao.insertItem(CustomModuleItem(
      id: 'item-permanent',
      moduleId: moduleId,
      title: '条目',
      createdAt: now,
      updatedAt: now,
    ));

    await moduleDao.deleteModule(moduleId);
    await moduleDao.permanentDeleteModule(moduleId);

    expect(await moduleDao.getModuleRaw(moduleId), isNull);
    expect(await designDao.getDesignRaw('design-permanent'), isNull);
    expect(await itemDao.getItemRaw('item-permanent'), isNull);
  });
}
