import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/people/person_list_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _TestPathProvider extends PathProviderPlatform {
  _TestPathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

class _TestAppProvider extends AppProvider {
  int refreshRelationsCalls = 0;
  String? mergedKeeperId;
  List<String>? mergedDuplicateIds;

  @override
  List<List<Person>> findDuplicatePeople() =>
      mergedKeeperId == null ? super.findDuplicatePeople() : [];

  @override
  Future<void> mergePeople(String keeperId, List<String> duplicateIds) async {
    mergedKeeperId = keeperId;
    mergedDuplicateIds = duplicateIds;
  }

  @override
  Future<({int newPersons, int newRelations, int conflicts})>
      refreshPersonRelations() async {
    refreshRelationsCalls++;
    return (newPersons: 0, newRelations: 0, conflicts: 0);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late PathProviderPlatform originalPathProvider;
  late _TestAppProvider provider;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir =
        await Directory.systemTemp.createTemp('mooknote-duplicate-dialog-');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(tempDir.path);
    await DatabaseHelper.instance.database;

    provider = _TestAppProvider();
    final now = DateTime.utc(2026, 12, 15);
    await provider.addPerson(Person(
      id: 'dialog-person-1',
      name: '亚瑟·高登',
      alternateNames: const ['Arthur Golden'],
      createdAt: now,
      updatedAt: now,
    ));
    await provider.addPerson(Person(
      id: 'dialog-person-2',
      name: 'Arthur Golden',
      createdAt: now,
      updatedAt: now,
    ));
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPathProvider;
    await tempDir.delete(recursive: true);
  });

  testWidgets('duplicate and keeper dialogs lay out without viewport errors',
      (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: PersonListPage()),
      ),
    );

    await tester.tap(find.byIcon(Icons.merge_type));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('疑似重复人物'), findsOneWidget);

    await tester.tap(find.text('亚瑟·高登 / Arthur Golden'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('选择保留的人物'), findsOneWidget);

    await tester.tap(find.text('亚瑟·高登').last);
    await tester.pumpAndSettle();
    expect(find.text('确认合并人物'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '合并'));
    await tester.pumpAndSettle();

    expect(provider.mergedKeeperId, 'dialog-person-1');
    expect(provider.mergedDuplicateIds, ['dialog-person-2']);
    expect(provider.refreshRelationsCalls, 0,
        reason: '合并已有的人物不能触发作品扫描和人物新增');
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();
    expect(provider.refreshRelationsCalls, 1,
        reason: '刷新按钮仍然调用作品扫描');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
