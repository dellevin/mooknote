import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/custom_module/custom_module_dao.dart';
import 'package:mooknote/data/custom_module/custom_module_design_dao.dart';
import 'package:mooknote/data/custom_module/custom_module_item_dao.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/custom_module/custom_module_detail_page.dart';
import 'package:mooknote/pages/custom_module/custom_module_form_page.dart';
import 'package:mooknote/pages/profile/module_layout_settings_page.dart';
import 'package:mooknote/widgets/detail_action_menu.dart';
import 'package:mooknote/widgets/immersive_detail_scaffold.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/theme/app_theme.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/app_back_button.dart';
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
  late CustomModuleItem item;
  late Future<bool?> detailResult;
  final now = DateTime(2026, 6, 1);
  final module = CustomModule(
      id: 'detail-module', name: '播客收藏', createdAt: now, updatedAt: now);
  final cover = File('assets/png_notion/empty.png').absolute.path;
  const fields = [
    CustomFieldDef(
        key: 'title', type: CustomFieldType.text, label: '名称', isTitle: true),
    CustomFieldDef(key: 'cover', type: CustomFieldType.poster, label: '封面'),
    CustomFieldDef(key: 'rating', type: CustomFieldType.rating, label: '评分'),
    CustomFieldDef(
        key: 'status',
        type: CustomFieldType.status,
        label: '状态',
        options: ['收听中', '已听完']),
    CustomFieldDef(key: 'author', type: CustomFieldType.text, label: '主播'),
    CustomFieldDef(key: 'tags', type: CustomFieldType.multiText, label: '主题'),
    CustomFieldDef(key: 'date', type: CustomFieldType.date, label: '开始日期'),
    CustomFieldDef(key: 'count', type: CustomFieldType.count, label: '收听次数'),
    CustomFieldDef(
        key: 'duration', type: CustomFieldType.duration, label: '收听时长'),
    CustomFieldDef(
        key: 'range', type: CustomFieldType.dateRange, label: '收听区间'),
    CustomFieldDef(
        key: 'progress', type: CustomFieldType.progress, label: '收听进度'),
    CustomFieldDef(key: 'body', type: CustomFieldType.longText, label: '收听感受'),
    CustomFieldDef(
        key: 'images', type: CustomFieldType.multiImage, label: '图片记录'),
    CustomFieldDef(
        key: 'extraCover', type: CustomFieldType.poster, label: '另一张封面'),
  ];

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('mooknote-custom-detail-');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(tempDir.path);
    await CustomModuleDao().insertModule(module);
    await CustomModuleDesignDao().insertDesign(CustomModuleDesign(
      id: 'active',
      moduleId: module.id,
      name: '新表单',
      fields: fields,
      isActive: true,
      createdAt: now,
      updatedAt: now,
    ));
    await CustomModuleDesignDao().insertDesign(CustomModuleDesign(
      id: 'old',
      moduleId: module.id,
      name: '旧表单',
      fields: const [
        CustomFieldDef(key: 'old', type: CustomFieldType.text, label: '旧字段')
      ],
      createdAt: now,
      updatedAt: now,
    ));
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPathProvider;
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'languageMode': 1});
    await UserPrefs.init();
    final db = await DatabaseHelper.instance.database;
    await db.delete('custom_module_items');
    item = CustomModuleItem(
      id: 'entry',
      moduleId: module.id,
      title: '那些值得反复听的日常故事',
      coverPath: cover,
      rating: 8.5,
      status: '收听中',
      createdAt: now,
      updatedAt: now,
      data: {
        'title': '那些值得反复听的日常故事',
        'cover': cover,
        'rating': 8.5,
        'status': '收听中',
        'author': '不赶时间的主播',
        'tags': ['生活', '访谈'],
        'date': '2026-06-01',
        'count': 3,
        'duration': 125,
        'range': {'start': '2026-06-01', 'end': '2026-06-03'},
        'progress': {'current': 3, 'total': 12},
        'body': '把日常的小事认真记下来。\n慢慢听，也慢慢想。',
        'images': [cover, cover],
        'extraCover': cover,
        'old': '切换表单后仍然保留',
        'unknown_key': '字段定义删除后仍然保留',
      },
    );
    await CustomModuleItemDao().insertItem(item);
  });

  Future<void> finishLoading(WidgetTester tester) async {
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 30));
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  }

  Future<void> pumpDetail(
    WidgetTester tester, {
    ThemeData? theme,
    double width = 390,
    double textScale = 1,
    String itemId = 'entry',
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MultiProvider(
      key: UniqueKey(),
      providers: [
        ChangeNotifierProvider(create: (_) => AppProvider()),
        ChangeNotifierProvider.value(value: UserPrefs()),
      ],
      child: MaterialApp(
        navigatorKey: navigatorKey,
        theme: theme ?? AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const Scaffold(body: Text('列表页')),
      ),
    ));
    detailResult = navigatorKey.currentState!.push<bool>(MaterialPageRoute(
      builder: (_) => CustomModuleDetailPage(module: module, itemId: itemId),
    ));
    await tester.pump();
    await finishLoading(tester);
  }

  testWidgets('layered detail preserves all fields and avoids duplicate title',
      (tester) async {
    await pumpDetail(tester);
    expect(
        find.byWidgetPredicate(
            (widget) => widget is SelectableText && widget.data == item.title),
        findsOneWidget);
    expect(find.text('名称'), findsNothing);
    expect(find.text('条目信息'), findsOneWidget);
    expect(find.textContaining('创建于'), findsNothing);
    expect(find.textContaining('更新于'), findsNothing);
    expect(find.text('不赶时间的主播'), findsOneWidget);
    expect(find.text('收听中'), findsOneWidget);
    expect(find.text('3 次'), findsOneWidget);
    expect(find.text('2小时5分'), findsOneWidget);
    expect(find.text('3/12'), findsOneWidget);
    expect(find.text('收听感受'), findsOneWidget);
    expect(find.text(item.data['body'] as String), findsOneWidget);
    expect(find.text('旧字段'), findsOneWidget);
    expect(find.text('切换表单后仍然保留'), findsOneWidget);
    expect(find.text('unknown_key'), findsOneWidget);
    expect(find.text('字段定义删除后仍然保留'), findsOneWidget);
    expect(find.text('另一张封面'), findsOneWidget);
    expect(find.byTooltip('切换样式'), findsOneWidget);
    expect(find.text('编辑').hitTestable(), findsNothing);
    expect(find.byTooltip('更多操作'), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline).hitTestable(), findsNothing);
    final menuPosition = tester.getCenter(find.byTooltip('更多操作'));
    expect(menuPosition.dx, greaterThan(300));
    expect(menuPosition.dy, greaterThan(700));
    expect(
        find.descendant(
            of: find.byType(AppBar),
            matching: find.byIcon(Icons.edit_outlined)),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'narrow and large text layouts support light, dark and glass themes',
      (tester) async {
    for (final theme in [
      AppTheme.lightTheme,
      AppTheme.darkTheme,
      AppTheme.frostedTheme
    ]) {
      await pumpDetail(tester, theme: theme, width: 320, textScale: 1.5);
      expect(
          find.byWidgetPredicate((widget) =>
              widget is SelectableText && widget.data == item.title),
          findsOneWidget);
      expect(tester.takeException(), isNull);
      for (final style in [0, 2, 3]) {
        await UserPrefs().setCustomModuleDetailPageStyle(style);
        await tester.pumpAndSettle();
        expect(
            find.byKey(ValueKey('custom-detail-style-$style')), findsOneWidget);
        expect(
            find.byWidgetPredicate((widget) =>
                widget is SelectableText && widget.data == item.title),
            findsOneWidget);
        expect(find.textContaining('创建于'), findsNothing);
        expect(find.textContaining('更新于'), findsNothing);
        await tester.ensureVisible(find.text('图片记录'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets(
      'missing cover uses placeholders and keeps cached status and rating',
      (tester) async {
    await tester.runAsync(() => CustomModuleItemDao().updateItem(item.copyWith(
          coverPath: null,
          data: {'title': item.title, 'body': '只有正文的条目'},
        )));
    await pumpDetail(tester, width: 320);
    for (final style in [0, 2, 3]) {
      await UserPrefs().setCustomModuleDetailPageStyle(style);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('custom-detail-cover')), findsNothing);
      expect(
          find.byWidgetPredicate((widget) =>
              widget is SelectableText && widget.data == item.title),
          findsOneWidget);
      expect(find.text('收听中'), findsOneWidget);
      expect(find.text('8.5'), findsOneWidget);
      expect(find.text('只有正文的条目'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('cover and image grid retain zoom preview', (tester) async {
    await pumpDetail(tester);
    await tester.tap(find.byKey(const ValueKey('custom-detail-cover')));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final image = find.bySemanticsLabel('查看图片 1').first;
    await tester.ensureVisible(image);
    await tester.tap(image);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(CustomModuleDetailPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('edit returns refreshed content and signals changes to list',
      (tester) async {
    await pumpDetail(tester, width: 550);
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑').hitTestable());
    await tester.pump();
    await finishLoading(tester);
    expect(find.byType(CustomModuleFormPage), findsOneWidget);
    await tester.runAsync(() => CustomModuleItemDao().updateItem(item.copyWith(
          title: '编辑后的标题',
          data: {...item.data, 'title': '编辑后的标题'},
        )));
    final formContext = tester.element(find.byType(CustomModuleFormPage));
    Navigator.pop(formContext, true);
    await tester.pump();
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 30));
      if (find.text('编辑后的标题').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(find.text('编辑后的标题'), findsWidgets);
    await tester.tap(find.byType(AppBackButton).first);
    await tester.pumpAndSettle();
    expect(await detailResult, isTrue);
  });

  testWidgets('delete stays behind menu and requires confirmation',
      (tester) async {
    await pumpDetail(tester);
    Future<void> openDelete() async {
      await tester.tap(find.byTooltip('更多操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除').hitTestable());
      await tester.pumpAndSettle();
    }

    await openDelete();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(
        await tester.runAsync(() => CustomModuleItemDao().getItemById(item.id)),
        isNotNull);
    await openDelete();
    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(FilledButton, '删除'),
    ));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(await detailResult, isTrue);
    expect(
        await tester.runAsync(() => CustomModuleItemDao().getItemById(item.id)),
        isNull);
  });

  testWidgets('missing entry still has working back navigation',
      (tester) async {
    await pumpDetail(tester, itemId: 'missing');
    expect(find.text('条目不存在'), findsOneWidget);
    await tester.tap(find.byType(AppBackButton).first);
    await tester.pumpAndSettle();
    expect(find.text('列表页'), findsOneWidget);
    expect(await detailResult, isFalse);
  });

  testWidgets('wide screens constrain reading width', (tester) async {
    await pumpDetail(tester, width: 1200);
    final content = find.byWidgetPredicate((widget) =>
        widget is ConstrainedBox && widget.constraints.maxWidth == 800);
    expect(content, findsOneWidget);
    expect(tester.getSize(content).width, 800);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(AppBackButton).first);
    await tester.pumpAndSettle();
    expect(await detailResult, isFalse);
  });

  testWidgets('entries remain readable after all form designs are deleted',
      (tester) async {
    await tester.runAsync(() async {
      final db = await DatabaseHelper.instance.database;
      await db.update('custom_module_designs', {'is_deleted': 1});
    });
    try {
      await pumpDetail(tester);
      expect(find.text(item.title), findsWidgets);
      expect(find.text('收听中'), findsWidgets);
      expect(find.text('unknown_key'), findsOneWidget);
      expect(find.text('字段定义删除后仍然保留'), findsOneWidget);
      expect(find.text(item.data['body'] as String), findsOneWidget);
      expect(find.byTooltip('切换样式'), findsOneWidget);
      expect(find.text('编辑').hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.runAsync(() async {
        final db = await DatabaseHelper.instance.database;
        await db.update('custom_module_designs', {'is_deleted': 0});
      });
    }
  });

  testWidgets('detail and layout settings share one persistent style selection',
      (tester) async {
    await pumpDetail(tester);
    expect(find.byType(DetailActionMenu), findsOneWidget);
    await tester.tap(find.byTooltip('切换样式'));
    await tester.pumpAndSettle();
    for (final name in ['默认样式', '浅色极简', '豆瓣风格']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('毛玻璃层叠'), findsNothing);
    await tester.tap(find.text('浅色极简'));
    await tester.pumpAndSettle();
    expect(UserPrefs().customModuleDetailPageStyle, 2);
    expect(find.byKey(const ValueKey('custom-detail-style-2')), findsOneWidget);

    final context = tester.element(find.byType(CustomModuleDetailPage));
    Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => const ModuleLayoutSettingsPage(type: 'custom'),
        ));
    await tester.pumpAndSettle();
    expect(find.text('浅色极简'), findsOneWidget);
    await tester.tap(find.text('详情页样式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('豆瓣风格'));
    await tester.pumpAndSettle();
    expect(UserPrefs().customModuleDetailPageStyle, 3);
    await tester.tap(find.byType(AppBackButton).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('custom-detail-style-3')), findsOneWidget);
    expect(find.text('8.5'), findsOneWidget);
    expect(find.text('评分'), findsNothing);
    expect(find.text('unknown_key'), findsOneWidget);
    expect(find.textContaining('创建于'), findsNothing);
    expect(find.textContaining('更新于'), findsNothing);

    await UserPrefs.init();
    await pumpDetail(tester);
    expect(find.byKey(const ValueKey('custom-detail-style-3')), findsOneWidget);
    expect(UserPrefs().detailPageStyleForType('movie'), 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'three styles use movie cover dimensions and distinct page structures',
      (tester) async {
    await pumpDetail(tester);
    final cover = find.byKey(const ValueKey('custom-detail-cover'));
    final title = find.byWidgetPredicate(
        (widget) => widget is SelectableText && widget.data == item.title);
    expect(tester.getSize(cover), const Size(390, 320));
    expect(tester.getTopLeft(title).dy,
        greaterThan(tester.getBottomLeft(cover).dy));
    expect(tester.getTopLeft(title).dx, 24);
    expect(find.byKey(const ValueKey('custom-detail-info-card-author')),
        findsNothing);

    await UserPrefs().setCustomModuleDetailPageStyle(2);
    await tester.pumpAndSettle();
    expect(tester.getSize(cover), const Size(160, 230));
    expect(tester.getCenter(cover).dx, 195);
    expect(tester.widget<SelectableText>(title).textAlign, TextAlign.center);
    final infoCard = tester.widget<Container>(
        find.byKey(const ValueKey('custom-detail-info-card-author')));
    final cardDecoration = infoCard.decoration! as BoxDecoration;
    expect(cardDecoration.color,
        AppTheme.lightTheme.colorScheme.surfaceContainerHigh);
    expect(cardDecoration.borderRadius, BorderRadius.circular(12));

    await UserPrefs().setCustomModuleDetailPageStyle(3);
    await tester.pumpAndSettle();
    expect(find.byType(ImmersiveDetailScaffold), findsOneWidget);
    expect(tester.getSize(cover), const Size(104, 150));
    expect(tester.getTopLeft(cover).dx, 20);
    expect(tester.getTopLeft(title).dx, 140);
    expect(tester.widget<SelectableText>(title).style!.color, Colors.white);
    final rating = tester.widget<Text>(find.text('8.5'));
    expect(rating.style!.color, const Color(0xFFFFB800));
    expect(find.byKey(const ValueKey('custom-detail-info-card-author')),
        findsNothing);
    final surface = tester.widget<Container>(
        find.byKey(const ValueKey('custom-detail-rounded-surface')));
    expect((surface.decoration! as BoxDecoration).borderRadius,
        const BorderRadius.vertical(top: Radius.circular(22)));
    final navigation = find.descendant(
      of: find.byType(ImmersiveDetailScaffold),
      matching: find.byType(AnimatedContainer),
    );
    expect(
        (tester.widget<AnimatedContainer>(navigation).decoration!
                as BoxDecoration)
            .color,
        Colors.transparent);
    await tester.drag(
        find.byType(SingleChildScrollView).first, const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(
        (tester.widget<AnimatedContainer>(navigation).decoration!
                as BoxDecoration)
            .color,
        AppTheme.lightTheme.colorScheme.surface);
    expect(tester.takeException(), isNull);
  });
}
