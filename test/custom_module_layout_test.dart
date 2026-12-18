import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/custom_module/custom_module_dao.dart';
import 'package:mooknote/data/custom_module/custom_module_design_dao.dart';
import 'package:mooknote/data/custom_module/custom_module_item_dao.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/custom_module/custom_module_tab_page.dart';
import 'package:mooknote/pages/profile/layout_settings_page.dart';
import 'package:mooknote/pages/profile/module_layout_settings_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/status_bar_shell.dart';
import 'package:mooknote/widgets/year_grid_view.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _TestPathProvider extends PathProviderPlatform {
  final String path;
  _TestPathProvider(this.path);
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late PathProviderPlatform originalPathProvider;
  final now = DateTime(2026, 6, 1);
  final module = CustomModule(
    id: 'layout-module',
    name: '播客',
    createdAt: now,
    updatedAt: now,
  );
  final noStatusModule = CustomModule(
    id: 'no-status-module',
    name: '收藏',
    createdAt: now,
    updatedAt: now,
  );

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('mooknote-custom-layout-');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(tempDir.path);
    for (final category in [module, noStatusModule]) {
      await CustomModuleDao().insertModule(category);
      await CustomModuleDesignDao().insertDesign(CustomModuleDesign(
        id: '${category.id}-design',
        moduleId: category.id,
        name: '表单',
        isActive: true,
        createdAt: now,
        updatedAt: now,
        fields: category == module
            ? const [
                CustomFieldDef(
                    key: 'status',
                    type: CustomFieldType.status,
                    label: '状态',
                    options: ['已完成', '进行中', '未开始']),
              ]
            : [],
      ));
    }
    for (final entry in [
      ('甲条目', '已完成', DateTime(2026, 6, 1)),
      ('乙条目', '进行中', DateTime(2025, 6, 1)),
      ('丙条目', null, DateTime(2025, 5, 1)),
      ('丁条目', '旧状态', DateTime(2024, 5, 1)),
    ]) {
      await CustomModuleItemDao().insertItem(CustomModuleItem(
        id: entry.$1,
        moduleId: module.id,
        title: entry.$1,
        status: entry.$2,
        createdAt: entry.$3,
        updatedAt: entry.$3,
      ));
    }
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPathProvider;
    await tempDir.delete(recursive: true);
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({'languageMode': 1});
    await UserPrefs.init();
  });

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(550, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppProvider()),
        ChangeNotifierProvider.value(value: UserPrefs()),
      ],
      child: MaterialApp(home: Scaffold(body: page)),
    ));
  }

  Future<void> loadTab(WidgetTester tester, CustomModule category) async {
    await pumpPage(tester, CustomModuleTabPage(module: category));
    for (var attempt = 0; attempt < 100; attempt++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 30));
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  }

  test('preferences preserve grid and persist independent layout options',
      () async {
    final prefs = UserPrefs();
    expect(prefs.customModuleItemLayoutStyle, 0);
    expect(prefs.customModuleDetailPageStyle, 0);
    expect(prefs.showCustomModuleStatusBar, isFalse);
    expect(prefs.customModuleStatusBarStyle, 0);
    await prefs.setCustomModuleLayoutStyle(1);
    await prefs.setCustomModuleItemLayoutStyle(2);
    await prefs.setCustomModuleDetailPageStyle(3);
    await prefs.setCustomModuleStatusBarStyle(3);
    await prefs.setShowCustomModuleStatusBar(true);
    await UserPrefs.init();
    expect(prefs.customModuleItemLayoutStyle, 2);
    expect(prefs.customModuleDetailPageStyle, 3);
    expect(prefs.detailPageStyleForType('movie'), 0);
    expect(prefs.customModuleStatusBarStyle, 3);
    expect(prefs.showCustomModuleStatusBar, isTrue);
    expect(prefs.customModuleLayoutStyle, 1);
  });

  test('removed frosted style falls back without shifting other style IDs',
      () async {
    final prefs = UserPrefs();
    await prefs.setCustomModuleDetailPageStyle(1);
    expect(prefs.customModuleDetailPageStyle, 0);
    await UserPrefs.init();
    expect(prefs.customModuleDetailPageStyle, 0);
    for (final style in [0, 2, 3]) {
      await prefs.setCustomModuleDetailPageStyle(style);
      await UserPrefs.init();
      expect(prefs.customModuleDetailPageStyle, style);
    }
  });

  testWidgets('layout entry opens custom category settings', (tester) async {
    await pumpPage(tester, const LayoutSettingsPage());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('自定义分类'));
    await tester.tap(find.text('自定义分类'));
    await tester.pumpAndSettle();
    expect(find.text('自定义分类布局'), findsOneWidget);
    expect(find.text('列表页布局样式'), findsOneWidget);
    expect(find.text('显示状态栏'), findsNothing);
    expect(find.text('状态栏样式'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    expect(find.text('详情页样式'), findsOneWidget);
  });

  testWidgets('settings reuse previews and save choices', (tester) async {
    await pumpPage(tester, const ModuleLayoutSettingsPage(type: 'custom'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('列表页布局样式'));
    await tester.pumpAndSettle();
    for (final label in ['海报网格', '列表', '大图卡片', '年份网格']) {
      expect(find.text(label), findsWidgets);
    }
    await tester.tap(find.text('列表').last);
    await tester.pumpAndSettle();
    expect(UserPrefs().customModuleItemLayoutStyle, 1);
    expect(find.text('状态栏样式'), findsOneWidget);
    expect(find.text('显示状态栏'), findsNothing);
    await tester.tap(find.text('状态栏样式'));
    await tester.pumpAndSettle();
    expect(find.text('显示状态栏'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(UserPrefs().showCustomModuleStatusBar, isTrue);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(find.text('下划线'), findsOneWidget);
    expect(find.text('芯片'), findsOneWidget);
    await tester.tap(find.text('下拉').last);
    await tester.pumpAndSettle();
    expect(UserPrefs().customModuleStatusBarStyle, 3);
    expect(find.text('显示状态栏'), findsNothing);
    await tester.tap(find.text('状态栏样式'));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(UserPrefs().showCustomModuleStatusBar, isFalse);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tester.tap(find.text('芯片').last);
    await tester.pumpAndSettle();
    expect(UserPrefs().customModuleStatusBarStyle, 2);
    expect(UserPrefs().showCustomModuleStatusBar, isFalse);
    expect(find.text('状态栏样式'), findsOneWidget);
    expect(find.text('显示状态栏'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('four layouts render and react to preference changes',
      (tester) async {
    await loadTab(tester, module);
    expect(find.byType(GridView), findsOneWidget);
    expect(find.byType(StatusBarShell), findsNothing);
    await UserPrefs().setCustomModuleItemLayoutStyle(1);
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('custom-module-layout-1')), findsOneWidget);
    expect(find.text('甲条目'), findsOneWidget);
    await UserPrefs().setCustomModuleItemLayoutStyle(2);
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('custom-module-layout-2')), findsOneWidget);
    await UserPrefs().setCustomModuleItemLayoutStyle(3);
    await tester.pumpAndSettle();
    expect(find.byType(YearGridView<CustomModuleItem>), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('filters include unset and legacy statuses; hiding shows all',
      (tester) async {
    await UserPrefs().setShowCustomModuleStatusBar(true);
    await loadTab(tester, module);
    var bar = tester.widget<StatusBarShell>(find.byType(StatusBarShell));
    expect(bar.tabs.map((tab) => tab.label),
        ['全部', '已完成', '进行中', '未开始', '旧状态', '未设置']);
    bar.onChanged(1);
    await tester.pumpAndSettle();
    expect(find.text('甲条目'), findsOneWidget);
    expect(find.text('乙条目'), findsNothing);
    await UserPrefs().setShowCustomModuleStatusBar(false);
    await tester.pumpAndSettle();
    expect(find.byType(StatusBarShell), findsNothing);
    expect(find.text('乙条目'), findsOneWidget);
    await UserPrefs().setShowCustomModuleStatusBar(true);
    await tester.pumpAndSettle();
    bar = tester.widget<StatusBarShell>(find.byType(StatusBarShell));
    bar.onChanged(5);
    await tester.pumpAndSettle();
    expect(find.text('丙条目'), findsOneWidget);
    expect(find.text('甲条目'), findsNothing);
    bar.onChanged(3);
    await tester.pumpAndSettle();
    expect(find.text('没有符合当前状态的条目'), findsOneWidget);
    for (var style = 0; style < 4; style++) {
      await UserPrefs().setCustomModuleStatusBarStyle(style);
      await tester.pumpAndSettle();
      expect(tester.widget<StatusBarShell>(find.byType(StatusBarShell)).style,
          style);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('no status field means no status bar', (tester) async {
    await UserPrefs().setShowCustomModuleStatusBar(true);
    await loadTab(tester, noStatusModule);
    expect(find.byType(StatusBarShell), findsNothing);
    expect(find.text('还没有条目'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
