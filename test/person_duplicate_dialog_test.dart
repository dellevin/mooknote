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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late PathProviderPlatform originalPathProvider;
  late AppProvider provider;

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

    provider = AppProvider();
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
      ChangeNotifierProvider.value(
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
  });
}
