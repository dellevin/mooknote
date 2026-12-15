import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/data/detail_page/detail_page_design_dao.dart';
import 'package:mooknote/data/detail_page/detail_page_design_refresh.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/detail_page/detail_page_design_editor_page.dart';
import 'package:mooknote/pages/detail_page/detail_page_design_list_page.dart';
import 'package:mooknote/pages/detail_page/detail_page_manage_page.dart';
import 'package:mooknote/pages/profile/module_layout_settings_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/app_back_button.dart';
import 'package:mooknote/widgets/custom_drawer.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:package_info_plus/package_info_plus.dart';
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
  late Database db;
  late DetailPageDesignDao dao;

  DetailPageDesign design(
    String id,
    String mediaType, {
    List<DetailPageModuleConfig>? modules,
  }) {
    final createdAt =
        DateTime.utc(2026, 1, 1).add(Duration(minutes: id.length));
    return DetailPageDesign(
      id: id,
      mediaType: mediaType,
      name: id,
      modules: modules ??
          DetailPageDesign.template(
            id: id,
            mediaType: mediaType,
            name: id,
            style: DetailPageModuleStyle.standard,
            createdAt: createdAt,
          ).modules,
      createdAt: createdAt,
      updatedAt: createdAt,
    );
  }

  Future<void> initPrefs([Map<String, Object> values = const {}]) async {
    SharedPreferences.setMockInitialValues({
      'detailReviewsMergedV1': true,
      'detailCharactersMergedV1': true,
      ...values,
    });
    await UserPrefs.init();
  }

  Future<void> pumpPage(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppProvider(),
        child: MaterialApp(
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.black),
          ),
          home: child,
        ),
      ),
    );
  }

  Future<T> runDb<T>(
    WidgetTester tester,
    Future<T> Function() operation,
  ) async {
    return (await tester.runAsync<T>(operation)) as T;
  }

  Future<void> pumpUntilFound(WidgetTester tester, Finder finder) async {
    for (var attempt = 0; attempt < 100; attempt++) {
      await tester.pump(const Duration(milliseconds: 30));
      if (finder.evaluate().isNotEmpty) {
        await tester.pump(const Duration(milliseconds: 350));
        return;
      }
      await tester.runAsync(() => Future<void>.delayed(
            const Duration(milliseconds: 20),
          ));
    }
    fail('Timed out waiting for $finder');
  }

  Future<void> pumpUntilGone(WidgetTester tester, Finder finder) async {
    for (var attempt = 0; attempt < 100; attempt++) {
      await tester.pump(const Duration(milliseconds: 30));
      if (finder.evaluate().isEmpty) {
        await tester.pump(const Duration(milliseconds: 350));
        return;
      }
      await tester.runAsync(() => Future<void>.delayed(
            const Duration(milliseconds: 20),
          ));
    }
    fail('Timed out waiting for $finder to disappear');
  }

  Future<void> pumpUntilCondition(
    WidgetTester tester,
    bool Function() condition,
  ) async {
    for (var attempt = 0; attempt < 100; attempt++) {
      if (condition()) return;
      await tester.pump(const Duration(milliseconds: 30));
      await tester.runAsync(() => Future<void>.delayed(
            const Duration(milliseconds: 20),
          ));
    }
    fail('Timed out waiting for condition');
  }

  Future<void> settleDialog(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('mooknote-detail-ui-test-');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TestPathProvider(tempDir.path);
    dao = DetailPageDesignDao();
  });

  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPathProvider;
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    await initPrefs();
    db = await DatabaseHelper.instance.database;
    await db.delete('detail_page_designs');
  });

  testWidgets('layout settings show the active custom detail style',
      (tester) async {
    for (final mediaType in DetailPageMediaType.values) {
      await tester.runAsync(
        () => dao.createDesign(design('active-$mediaType', mediaType)),
      );

      await pumpPage(
        tester,
        ModuleLayoutSettingsPage(type: mediaType),
      );
      await tester.scrollUntilVisible(
        find.text('详情页样式'),
        500,
        scrollable: find.byType(Scrollable).first,
      );
      await pumpUntilFound(tester, find.text('自定义方案'));

      expect(find.text('自定义方案'), findsOneWidget);
    }
  });

  testWidgets('choosing a legacy style deactivates the custom design',
      (tester) async {
    await tester.runAsync(
      () => dao.createDesign(
        design('active-movie', DetailPageMediaType.movie),
      ),
    );

    await pumpPage(
      tester,
      const ModuleLayoutSettingsPage(type: DetailPageMediaType.movie),
    );
    await tester.scrollUntilVisible(
      find.text('详情页样式'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await pumpUntilFound(tester, find.text('自定义方案'));

    await tester.tap(find.text('详情页样式'));
    await settleDialog(tester);
    await tester.tap(find.text('豆瓣风格').last);
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pump(const Duration(milliseconds: 350));

    expect(
      await runDb(
        tester,
        () => dao.getActiveDesign(DetailPageMediaType.movie),
      ),
      isNull,
    );
    expect(
      UserPrefs().detailPageStyleForType(DetailPageMediaType.movie),
      3,
    );
    expect(find.text('豆瓣风格'), findsOneWidget);
  });

  testWidgets('overview shows counts and refreshing after type activation',
      (tester) async {
    await tester.runAsync(
        () => dao.createDesign(design('Movie 1', DetailPageMediaType.movie)));
    await tester.runAsync(
        () => dao.createDesign(design('Movie 2', DetailPageMediaType.movie)));
    await tester.runAsync(
        () => dao.createDesign(design('Book 1', DetailPageMediaType.book)));
    await tester.runAsync(
        () => dao.setActiveDesign(DetailPageMediaType.movie, 'Movie 2'));

    await pumpPage(tester, const DetailPageManagePage());
    await pumpUntilFound(tester, find.text('Movie 2'));

    expect(find.text('Book 1'), findsOneWidget);
    expect(find.text('2 套方案'), findsOneWidget);
    expect(find.text('1 套方案'), findsOneWidget);
    expect(find.text('0 套方案'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('detail-type-movie')));
    await pumpUntilFound(tester, find.text('Movie 1'));
    final movieOneCard = find.byKey(const ValueKey('detail-design-Movie 1'));
    expect(
      find.descendant(of: movieOneCard, matching: find.text('使用中')),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const ValueKey('detail-activate-Movie 1')),
    );
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(
          const Duration(milliseconds: 120),
        ));
    await pumpUntilFound(
      tester,
      find.descendant(
        of: find.byKey(const ValueKey('detail-design-Movie 1')),
        matching: find.byIcon(Icons.radio_button_checked),
      ),
    );

    final movie = await runDb(
        tester, () => dao.getActiveDesign(DetailPageMediaType.movie));
    final book = await runDb(
        tester, () => dao.getActiveDesign(DetailPageMediaType.book));
    expect(movie?.id, 'Movie 1');
    expect(book?.id, 'Book 1');
    final activeButton = tester.widget<IconButton>(
      find.byKey(const ValueKey('detail-activate-Movie 1')),
    );
    expect(activeButton.onPressed, isNotNull);

    await tester.tap(
      find.descendant(
        of: movieOneCard,
        matching: find.byIcon(Icons.more_vert),
      ),
    );
    await settleDialog(tester);
    await tester.tap(find.text('删除'));
    await settleDialog(tester);

    expect(find.text('无法删除使用中的方案'), findsOneWidget);
    expect(find.text('请先激活同类型的另一套方案，再删除当前方案。'), findsOneWidget);
    await tester.tap(find.text('我知道了'));
    await settleDialog(tester);
    expect(
      await runDb(
          tester, () => dao.getDesignsForType(DetailPageMediaType.movie)),
      hasLength(2),
    );

    await tester.tap(find.byType(AppBackButton));
    await pumpUntilGone(tester, find.byType(DetailPageDesignListPage));
    expect(find.text('Movie 1'), findsOneWidget);
  });

  testWidgets('active design can be deactivated from its action menu',
      (tester) async {
    await tester.runAsync(
      () => dao.createDesign(design('Movie 1', DetailPageMediaType.movie)),
    );

    await pumpPage(
      tester,
      const DetailPageDesignListPage(
        mediaType: DetailPageMediaType.movie,
      ),
    );
    await pumpUntilFound(tester, find.text('Movie 1'));

    final card = find.byKey(const ValueKey('detail-design-Movie 1'));
    await tester.tap(
      find.descendant(of: card, matching: find.byIcon(Icons.more_vert)),
    );
    await settleDialog(tester);
    expect(find.text('取消激活'), findsOneWidget);

    await tester.tap(find.text('取消激活'));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await pumpUntilFound(
      tester,
      find.descendant(
        of: card,
        matching: find.byIcon(Icons.radio_button_off),
      ),
    );

    expect(
      await runDb(
        tester,
        () => dao.getActiveDesign(DetailPageMediaType.movie),
      ),
      isNull,
    );
    expect(
      find.descendant(of: card, matching: find.byIcon(Icons.radio_button_off)),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'movie editor focuses on header styles and preserves other modules',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final legacyModules = jsonEncode([
      {'id': 'summary', 'visible': false},
      {'id': 'reviews', 'visible': false},
    ]);
    await initPrefs({
      'detailPageStyle_movie': 3,
      'detailModules_movie': legacyModules,
    });

    await pumpPage(
        tester,
        const DetailPageDesignListPage(
          mediaType: DetailPageMediaType.movie,
        ));
    await pumpUntilFound(tester, find.text('还没有详情页方案'));

    await tester.tap(find.text('新建方案'));
    await settleDialog(tester);

    final doubanChip = tester.widget<ChoiceChip>(
      find.byKey(const ValueKey('detail-template-douban')),
    );
    expect(doubanChip.selected, isTrue);

    await tester.enterText(find.byType(TextField), '我的方案');
    await tester.tap(find.text('创建'));
    await pumpUntilFound(tester, find.byType(DetailPageDesignEditorPage));

    final created = await runDb(
        tester, () => dao.getActiveDesign(DetailPageMediaType.movie));
    expect(created, isNotNull);
    expect(created!.name, '我的方案');
    expect(
      created.modules.map((module) => module.id).take(4),
      ['header', 'summary', 'reviews', 'credits'],
    );
    expect(
      created.modules.firstWhere((module) => module.id == 'summary').visible,
      isFalse,
    );
    expect(
      created.modules.firstWhere((module) => module.id == 'reviews').visible,
      isFalse,
    );
    expect(created.modules.map((module) => module.style),
        everyElement(DetailPageModuleStyle.douban));
    expect(UserPrefs().detailPageStyleForType(DetailPageMediaType.movie), 3);
    expect(UserPrefs().prefs.getString('detailModules_movie'), legacyModules);

    expect(find.byKey(const ValueKey('detail-preview-header')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('detail-preview-credits')), findsOneWidget);
    expect(find.byKey(const ValueKey('detail-preview-genres')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('detail-preview-summary')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('detail-preview-reviews')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('detail-preview-header')));
    await settleDialog(tester);
    expect(find.text('选择头图样式'), findsOneWidget);
    expect(find.text('横向大图'), findsOneWidget);
    expect(find.text('居中海报'), findsOneWidget);
    expect(find.text('豆瓣信息'), findsOneWidget);
    expect(find.text('沉浸式封面'), findsOneWidget);
    expect(find.text('杂志封面'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('detail-style-header-minimal')),
    );
    await settleDialog(tester);

    await tester.ensureVisible(
      find.byKey(const ValueKey('detail-preview-credits')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('detail-preview-credits')));
    await settleDialog(tester);
    for (final style in DetailPageModuleStyle.movieCreditsValues) {
      expect(
        find.byKey(ValueKey('detail-style-credits-$style')),
        findsOneWidget,
      );
    }
    await tester.tap(
      find.byKey(const ValueKey('detail-style-credits-minimal')),
    );
    await settleDialog(tester);

    await tester.ensureVisible(
      find.byKey(const ValueKey('detail-preview-genres')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('detail-preview-genres')));
    await settleDialog(tester);
    for (final style in DetailPageModuleStyle.movieGenresValues) {
      expect(
        find.byKey(ValueKey('detail-style-genres-$style')),
        findsOneWidget,
      );
    }
    final iconOption = find.byKey(
      const ValueKey('detail-style-genres-icon_tags'),
    );
    await tester.ensureVisible(iconOption);
    await tester.pump();
    await tester.tap(iconOption);
    await settleDialog(tester);

    for (final moduleId in [
      DetailPageModuleId.characters,
      DetailPageModuleId.people,
    ]) {
      final preview = find.byKey(ValueKey('detail-preview-$moduleId'));
      await tester.scrollUntilVisible(
        preview,
        160,
        scrollable: find.descendant(
          of: find.byType(ReorderableListView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pump();
      await tester.tap(preview);
      await settleDialog(tester);
      final styles = moduleId == DetailPageModuleId.characters
          ? DetailPageModuleStyle.movieCharacterValues
          : DetailPageModuleStyle.moviePeopleValues;
      for (final style in styles) {
        expect(
          find.byKey(ValueKey('detail-style-$moduleId-$style')),
          findsOneWidget,
        );
      }
      final showAll = find.byKey(
        const ValueKey('detail-character-count-all'),
      );
      await tester.ensureVisible(showAll);
      await tester.pump();
      await tester.tap(showAll);
      await tester.pump();
      final countInput = find.byKey(
        const ValueKey('detail-character-count-input'),
      );
      expect(tester.widget<TextField>(countInput).enabled, isFalse);

      final showLimited = find.byKey(
        const ValueKey('detail-character-count-limited'),
      );
      await tester.tap(showLimited);
      await tester.pump();
      expect(tester.widget<TextField>(countInput).enabled, isTrue);
      await tester.enterText(
        countInput,
        moduleId == DetailPageModuleId.characters ? '6' : '10',
      );
      await tester.pump();

      if (moduleId == DetailPageModuleId.characters) {
        await tester.tap(showAll);
        await tester.pump();
      }
      final selectedStyle = moduleId == DetailPageModuleId.characters
          ? DetailPageModuleStyle.grid
          : DetailPageModuleStyle.list;
      final selectedOption = find.byKey(
        ValueKey('detail-style-$moduleId-$selectedStyle'),
      );
      await tester.ensureVisible(selectedOption);
      await tester.pump();
      await tester.tap(selectedOption);
      await settleDialog(tester);
    }

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('detail-preview-summary')),
      160,
      scrollable: find.descendant(
        of: find.byType(ReorderableListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('detail-preview-summary')));
    await settleDialog(tester);
    for (final style in DetailPageModuleStyle.movieSummaryValues) {
      expect(
        find.byKey(ValueKey('detail-style-summary-$style')),
        findsOneWidget,
      );
    }
    final readingOption = find.byKey(
      const ValueKey('detail-style-summary-reading'),
    );
    await tester.ensureVisible(readingOption);
    await tester.pump();
    await tester.tap(readingOption);
    await settleDialog(tester);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('detail-preview-reviews')),
      160,
      scrollable: find.descendant(
        of: find.byType(ReorderableListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('detail-preview-reviews')));
    await settleDialog(tester);
    for (final style in DetailPageModuleStyle.movieReviewValues) {
      expect(
        find.byKey(ValueKey('detail-style-reviews-$style')),
        findsOneWidget,
      );
    }
    expect(
      find.byKey(const ValueKey('detail-style-reviews-focus')),
      findsNothing,
    );
    final showAllReviews = find.byKey(
      const ValueKey('detail-character-count-all'),
    );
    await tester.ensureVisible(showAllReviews);
    await tester.pump();
    await tester.tap(showAllReviews);
    await tester.pump();
    final reviewCountInput = find.byKey(
      const ValueKey('detail-character-count-input'),
    );
    expect(tester.widget<TextField>(reviewCountInput).enabled, isFalse);

    final limitedReviews = find.byKey(
      const ValueKey('detail-character-count-limited'),
    );
    await tester.tap(limitedReviews);
    await tester.pump();
    expect(tester.widget<TextField>(reviewCountInput).enabled, isTrue);
    await tester.enterText(reviewCountInput, '5');
    await tester.pump();

    final cardReviewOption = find.byKey(
      const ValueKey('detail-style-reviews-card'),
    );
    await tester.ensureVisible(cardReviewOption);
    await tester.pump();
    await tester.tap(cardReviewOption);
    await settleDialog(tester);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('detail-preview-header')),
      -200,
      scrollable: find.descendant(
        of: find.byType(ReorderableListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pump();

    expect(find.text('下方内容显示方式'), findsOneWidget);
    final headerRect = tester.getRect(
      find.byKey(const ValueKey('detail-preview-header')),
    );
    final layoutRect = tester.getRect(
      find.byKey(const ValueKey('detail-content-layout-setting')),
    );
    expect(layoutRect.top, greaterThanOrEqualTo(headerRect.bottom));
    await tester.tap(
      find.byKey(const ValueKey('detail-content-layout-tabs')),
    );
    await tester.pump();

    final revisionBeforeSave = detailPageDesignRevision.value;
    await pumpUntilCondition(
      tester,
      () => detailPageDesignRevision.value > revisionBeforeSave,
    );
    expect(find.text('保存'), findsNothing);
    await tester.tap(find.byType(AppBackButton));
    await pumpUntilGone(tester, find.byType(DetailPageDesignEditorPage));

    final saved = (await runDb(
            tester, () => dao.getDesignsForType(DetailPageMediaType.movie)))
        .single;
    expect(
      saved.modules.firstWhere((module) => module.id == 'header').style,
      DetailPageModuleStyle.minimal,
    );
    expect(saved.contentLayout, DetailPageContentLayout.tabs);
    expect(
      saved.modules.firstWhere((module) => module.id == 'credits').style,
      DetailPageModuleStyle.minimal,
    );
    expect(
      saved.modules.firstWhere((module) => module.id == 'genres').style,
      DetailPageModuleStyle.iconTags,
    );
    expect(
      saved.modules.firstWhere((module) => module.id == 'characters').style,
      DetailPageModuleStyle.grid,
    );
    expect(
      saved.modules
          .firstWhere((module) => module.id == 'characters')
          .previewCount,
      0,
    );
    expect(
      saved.modules.firstWhere((module) => module.id == 'people').style,
      DetailPageModuleStyle.list,
    );
    expect(
      saved.modules.firstWhere((module) => module.id == 'people').previewCount,
      10,
    );
    expect(
      saved.modules.firstWhere((module) => module.id == 'summary').style,
      DetailPageModuleStyle.reading,
    );
    expect(
      saved.modules.firstWhere((module) => module.id == 'summary').visible,
      isFalse,
    );
    expect(
      saved.modules.firstWhere((module) => module.id == 'reviews').style,
      DetailPageModuleStyle.card,
    );
    expect(
      saved.modules.firstWhere((module) => module.id == 'reviews').previewCount,
      5,
    );
    expect(
      saved.modules.firstWhere((module) => module.id == 'reviews').visible,
      isFalse,
    );
    expect(detailPageDesignRevision.value, greaterThan(revisionBeforeSave));
  });

  testWidgets(
      'movie editor exposes header, metadata, people, summary, and reviews',
      (tester) async {
    final seeded = design('Header only', DetailPageMediaType.movie);
    await tester.runAsync(() => dao.createDesign(seeded));
    final stored = (await runDb(
            tester, () => dao.getDesignsForType(DetailPageMediaType.movie)))
        .single;

    await pumpPage(
      tester,
      DetailPageDesignEditorPage(
        mediaType: DetailPageMediaType.movie,
        design: stored,
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('detail-module-header')), findsOneWidget);
    expect(find.byKey(const ValueKey('detail-module-credits')), findsOneWidget);
    expect(find.byKey(const ValueKey('detail-module-genres')), findsOneWidget);

    for (final moduleId in [
      DetailPageModuleId.characters,
      DetailPageModuleId.people,
    ]) {
      await tester.scrollUntilVisible(
        find.byKey(ValueKey('detail-preview-$moduleId')),
        160,
        scrollable: find.descendant(
          of: find.byType(ReorderableListView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pump();
      expect(
        find.byKey(ValueKey('detail-module-$moduleId')),
        findsOneWidget,
      );
    }

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('detail-preview-summary')),
      160,
      scrollable: find.descendant(
        of: find.byType(ReorderableListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('detail-module-summary')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('detail-preview-reviews')),
      160,
      scrollable: find.descendant(
        of: find.byType(ReorderableListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('detail-module-reviews')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final mediaType in [
    DetailPageMediaType.movie,
    DetailPageMediaType.book,
    DetailPageMediaType.game,
  ]) {
    testWidgets('$mediaType module style changes save automatically',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final seeded = design('Auto save $mediaType', mediaType);
      await tester.runAsync(() => dao.createDesign(seeded));
      final stored = (await runDb(
        tester,
        () => dao.getDesignsForType(mediaType),
      ))
          .single;

      await pumpPage(
        tester,
        DetailPageDesignEditorPage(
          mediaType: mediaType,
          design: stored,
        ),
      );
      await tester.pump();

      expect(find.text('保存'), findsNothing);
      await tester.tap(
        find.byKey(const ValueKey('detail-preview-header')),
      );
      await settleDialog(tester);
      final revisionBeforeSave = detailPageDesignRevision.value;
      await tester.tap(
        find.byKey(const ValueKey('detail-style-header-minimal')),
      );
      await settleDialog(tester);
      await pumpUntilCondition(
        tester,
        () => detailPageDesignRevision.value > revisionBeforeSave,
      );

      final saved = (await runDb(
        tester,
        () => dao.getDesignsForType(mediaType),
      ))
          .single;
      expect(
        saved.modules
            .firstWhere((module) => module.id == DetailPageModuleId.header)
            .style,
        DetailPageModuleStyle.minimal,
      );
    });
  }

  testWidgets('book editor exposes and auto-saves the content layout selector',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final seeded = design('Book layout', DetailPageMediaType.book);
    await tester.runAsync(() => dao.createDesign(seeded));
    final stored = (await runDb(
      tester,
      () => dao.getDesignsForType(DetailPageMediaType.book),
    ))
        .single;

    await pumpPage(
      tester,
      DetailPageDesignEditorPage(
        mediaType: DetailPageMediaType.book,
        design: stored,
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('detail-content-layout-setting')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('detail-content-layout-tabs')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('detail-content-layout-vertical')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey('detail-content-layout-tabs')),
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('detail-editor-tab-detail')),
      findsOneWidget,
    );

    final revisionBeforeSave = detailPageDesignRevision.value;
    await pumpUntilCondition(
      tester,
      () => detailPageDesignRevision.value > revisionBeforeSave,
    );
    expect(find.text('保存'), findsNothing);

    final saved = (await runDb(
      tester,
      () => dao.getDesignsForType(DetailPageMediaType.book),
    ))
        .single;
    expect(saved.contentLayout, DetailPageContentLayout.tabs);
  });

  testWidgets('book credits picker labels focus style as author spotlight',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final seeded = design('Book credits label', DetailPageMediaType.book);
    await tester.runAsync(() => dao.createDesign(seeded));
    final stored = (await runDb(
      tester,
      () => dao.getDesignsForType(DetailPageMediaType.book),
    ))
        .single;

    await pumpPage(
      tester,
      DetailPageDesignEditorPage(
        mediaType: DetailPageMediaType.book,
        design: stored,
      ),
    );
    await tester.pump();

    await tester.tap(
      find.byKey(const ValueKey('detail-preview-credits')),
    );
    await settleDialog(tester);

    expect(find.text('作者突出'), findsOneWidget);
    expect(find.text('导演突出'), findsNothing);
    expect(
      find.byKey(const ValueKey('detail-style-credits-focus')),
      findsOneWidget,
    );
  });

  for (final mediaCase in [
    (
      mediaType: DetailPageMediaType.book,
      extraTabs: const ['progress', 'excerpts'],
    ),
    (
      mediaType: DetailPageMediaType.game,
      extraTabs: const ['progress', 'screenshots'],
    ),
  ]) {
    testWidgets(
        '${mediaCase.mediaType} tab editor groups details and extra tabs',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final seeded = design('Tab editor', mediaCase.mediaType).copyWith(
        contentLayout: DetailPageContentLayout.tabs,
      );
      await tester.runAsync(() => dao.createDesign(seeded));
      final stored = (await runDb(
        tester,
        () => dao.getDesignsForType(mediaCase.mediaType),
      ))
          .single;

      await pumpPage(
        tester,
        DetailPageDesignEditorPage(
          mediaType: mediaCase.mediaType,
          design: stored,
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey('detail-editor-tab-detail')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('detail-editor-tab-credits')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('detail-editor-tab-genres')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('detail-editor-tab-summary')),
        findsNothing,
      );
      for (final id in mediaCase.extraTabs) {
        await tester.scrollUntilVisible(
          find.byKey(ValueKey('detail-editor-tab-$id')),
          160,
          scrollable: find.descendant(
            of: find.byKey(const ValueKey('detail-editor-tabs')),
            matching: find.byType(Scrollable),
          ),
        );
        expect(
          find.byKey(ValueKey('detail-editor-tab-$id')),
          findsOneWidget,
        );
      }
      expect(
        find.byKey(const ValueKey('detail-editor-tab-extra')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('automatic save preserves unknown modules', (tester) async {
    final seeded = design(
      'Unknown',
      DetailPageMediaType.book,
      modules: [
        DetailPageModuleConfig(
          id: DetailPageModuleId.header,
          visible: false,
        ),
        DetailPageModuleConfig(id: DetailPageModuleId.summary),
        DetailPageModuleConfig(id: 'future-module'),
      ],
    );
    await tester.runAsync(() => dao.createDesign(seeded));
    final stored = (await runDb(
            tester, () => dao.getDesignsForType(DetailPageMediaType.book)))
        .single;

    await pumpPage(
      tester,
      DetailPageDesignEditorPage(
        mediaType: DetailPageMediaType.book,
        design: stored,
      ),
    );
    await tester.pump();

    final headerPreview = find.byKey(const ValueKey('detail-preview-header'));
    await tester.tap(headerPreview);
    await settleDialog(tester);
    final headerSwitch = tester.widget<Switch>(
      find.byKey(const ValueKey('detail-visible-header')),
    );
    expect(headerSwitch.value, isFalse);
    await tester.tap(find.byTooltip('关闭'));
    await settleDialog(tester);

    final summaryPreview = find.byKey(const ValueKey('detail-preview-summary'));
    await tester.ensureVisible(summaryPreview);
    await tester.pump();
    await tester.tap(summaryPreview);
    await settleDialog(tester);
    final revisionBeforeSave = detailPageDesignRevision.value;
    await tester.tap(find.byKey(const ValueKey('detail-visible-summary')));
    await settleDialog(tester);
    await pumpUntilCondition(
      tester,
      () => detailPageDesignRevision.value > revisionBeforeSave,
    );

    expect(find.text('保存'), findsNothing);
    expect(find.text('未保存'), findsNothing);
    await tester.tap(find.byType(AppBackButton));
    await pumpUntilGone(tester, find.byType(DetailPageDesignEditorPage));

    final saved = (await runDb(
            tester, () => dao.getDesignsForType(DetailPageMediaType.book)))
        .single;
    expect(
      saved.modules.where((module) => module.id == 'future-module'),
      hasLength(1),
    );
    expect(
      saved.modules.firstWhere((module) => module.id == 'future-module').style,
      DetailPageModuleStyle.standard,
    );
    expect(
      saved.modules.firstWhere((module) => module.id == 'summary').visible,
      isFalse,
    );
    expect(
      saved.modules.firstWhere((module) => module.id == 'header').visible,
      isFalse,
    );
  });

  testWidgets('extra entry styles support vertical and tab child settings',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final seeded = design('Extra styles', DetailPageMediaType.movie);
    await tester.runAsync(() => dao.createDesign(seeded));
    final stored = (await runDb(
            tester, () => dao.getDesignsForType(DetailPageMediaType.movie)))
        .single;

    await pumpPage(
      tester,
      DetailPageDesignEditorPage(
        mediaType: DetailPageMediaType.movie,
        design: stored,
      ),
    );
    await tester.pump();

    Future<void> openExtraPicker() async {
      final preview = find.byKey(const ValueKey('detail-preview-extra'));
      await tester.scrollUntilVisible(
        preview,
        160,
        scrollable: find.descendant(
          of: find.byType(ReorderableListView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pump();
      await tester.tap(preview);
      await settleDialog(tester);
    }

    await openExtraPicker();
    for (final style in DetailPageModuleStyle.movieExtraValues) {
      expect(
        find.byKey(ValueKey('detail-style-extra-$style')),
        findsOneWidget,
      );
    }
    await tester.ensureVisible(
      find.byKey(const ValueKey('detail-style-extra-outline')),
    );
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('detail-style-extra-outline')),
    );
    await settleDialog(tester);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('detail-content-layout-tabs')),
      -200,
      scrollable: find.descendant(
        of: find.byType(ReorderableListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('detail-content-layout-tabs')));
    await tester.pump();

    expect(
      find.byKey(const ValueKey('detail-editor-tab-detail')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('detail-editor-tab-credits')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('detail-editor-tab-genres')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('detail-editor-tab-summary')),
      findsNothing,
    );
    expect(
        find.byKey(const ValueKey('detail-preview-credits')), findsOneWidget);
    expect(find.byKey(const ValueKey('detail-preview-genres')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('detail-preview-summary')), findsOneWidget);
    expect(find.byKey(const ValueKey('detail-preview-extra')), findsNothing);

    Future<void> openChildPicker(String childId) async {
      final tab = find.byKey(ValueKey('detail-editor-tab-$childId'));
      await tester.scrollUntilVisible(
        tab,
        120,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('detail-editor-tabs')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(tab);
      await tester.pump();
      await tester.tap(find.byKey(ValueKey('detail-preview-$childId')));
      await settleDialog(tester);
    }

    await openChildPicker('progress');
    for (final style in DetailPageModuleStyle.movieProgressValues) {
      expect(
        find.byKey(ValueKey('detail-style-progress-$style')),
        findsOneWidget,
      );
    }
    await tester.ensureVisible(
      find.byKey(const ValueKey('detail-style-progress-grid')),
    );
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('detail-style-progress-grid')),
    );
    await settleDialog(tester);

    await openChildPicker('posters');
    for (final style in DetailPageModuleStyle.moviePosterValues) {
      expect(
        find.byKey(ValueKey('detail-style-posters-$style')),
        findsOneWidget,
      );
    }
    await tester.ensureVisible(
      find.byKey(const ValueKey('detail-style-posters-card')),
    );
    await tester.pump();
    final revisionBeforeSave = detailPageDesignRevision.value;
    await tester.tap(
      find.byKey(const ValueKey('detail-style-posters-card')),
    );
    await settleDialog(tester);
    await pumpUntilCondition(
      tester,
      () => detailPageDesignRevision.value > revisionBeforeSave,
    );
    expect(find.text('保存'), findsNothing);

    final saved = (await runDb(
            tester, () => dao.getDesignsForType(DetailPageMediaType.movie)))
        .single;
    final extra = saved.modules.firstWhere(
      (module) => module.id == DetailPageModuleId.extra,
    );
    expect(saved.contentLayout, DetailPageContentLayout.tabs);
    expect(extra.style, DetailPageModuleStyle.outline);
    expect(extra.childStyles['progress'], DetailPageModuleStyle.grid);
    expect(extra.childStyles['posters'], DetailPageModuleStyle.card);
    expect(tester.takeException(), isNull);
  });

  testWidgets('drawer keeps detail designs when all old tools are disabled',
      (tester) async {
    const optionalToolKeys = [
      'showSidebarEncounter',
      'showSidebarStroll',
      'showSidebarWatchlist',
      'showSidebarReviewed',
      'showSidebarPlaylist',
      'showSidebarCalendar',
      'showSidebarPerson',
      'showSidebarPublisher',
      'showSidebarMovieReview',
      'showSidebarBookReview',
      'showSidebarExcerpt',
      'showSidebarGallery',
      'showSidebarTags',
      'showSidebarCustomModule',
    ];
    await initPrefs({
      for (final key in optionalToolKeys) key: false,
      'showSidebarHeatmap': false,
      'showSidebarRecent': false,
      'showSidebarQuickActions': false,
    });
    PackageInfo.setMockInitialValues(
      appName: 'mooknote',
      packageName: 'com.example.mooknote',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );

    await pumpPage(
      tester,
      const Material(
        child: SizedBox(
          width: 360,
          child: CustomDrawer(embedded: true, isOpen: true),
        ),
      ),
    );
    await pumpUntilFound(tester, find.text('自定义详情页'));

    expect(find.text('自定义分类'), findsNothing);
  });
}
