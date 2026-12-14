import 'dart:async';
import 'dart:ui' show CheckedState;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/pages/profile/cache_cleaner_page.dart';
import 'package:mooknote/services/sync/cache_cleaner.dart';

class _FakeCacheCleaner extends CacheCleaner {
  _FakeCacheCleaner(this.scan);

  CacheScanResult scan;
  int analyzeCalls = 0;
  int cleanCalls = 0;
  Set<CacheCategory>? cleanedCategories;
  Completer<CacheCleanResult>? cleanCompleter;
  Completer<CacheScanResult>? analyzeCompleter;
  CacheScanProgressCallback? onProgress;
  Object? nextAnalyzeError;

  @override
  Future<CacheScanResult> analyze({
    CacheScanProgressCallback? onProgress,
  }) async {
    analyzeCalls++;
    this.onProgress = onProgress;
    final error = nextAnalyzeError;
    nextAnalyzeError = null;
    if (error != null) throw error;
    final completer = analyzeCompleter;
    if (completer != null) return completer.future;
    return scan;
  }

  @override
  Future<CacheCleanResult> clean(Set<CacheCategory> categories) {
    cleanCalls++;
    cleanedCategories = Set.of(categories);
    return cleanCompleter?.future ??
        Future.value(const CacheCleanResult(
          images: 0,
          temp: 1,
          systemCache: 1,
          emptyDirs: 1,
        ));
  }
}

const _scan = CacheScanResult(
  images: 2,
  imagesSize: 200,
  temp: 3,
  tempSize: 300,
  systemCache: 4,
  systemCacheSize: 400,
  emptyDirs: 5,
);

Future<void> _pumpPage(
  WidgetTester tester,
  _FakeCacheCleaner cleaner, {
  double textScale = 1.0,
  Size surfaceSize = const Size(800, 1400),
}) async {
  tester.view.physicalSize = surfaceSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: child!,
    ),
    home: CacheCleanerPage(cleaner: cleaner),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('risk groups put regenerable categories first and images last',
      (tester) async {
    final cleaner = _FakeCacheCleaner(_scan);
    await _pumpPage(tester, cleaner);

    final values = tester
        .widgetList<Checkbox>(find.byType(Checkbox))
        .map((checkbox) => checkbox.value)
        .toList();
    expect(values, [true, true, true, false]);
    expect(find.text('可放心清理'), findsOneWidget);
    expect(find.text('建议检查'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('cache-category-temp'))).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const Key('cache-category-images'))).dy,
      ),
    );
    expect(find.textContaining('12 项'), findsOneWidget);
    expect(find.byKey(const Key('cache-last-analysis')), findsOneWidget);
    expect(find.text('扫描完整'), findsOneWidget);
  });

  testWidgets('canceling confirmation does not clean anything', (tester) async {
    final cleaner = _FakeCacheCleaner(_scan);
    await _pumpPage(tester, cleaner);

    await tester.tap(find.byKey(const Key('cache-clean-button')));
    await tester.pumpAndSettle();
    expect(find.text('确认清理'), findsOneWidget);
    expect(find.textContaining('临时文件'), findsWidgets);
    expect(find.textContaining('孤立图片'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(cleaner.cleanCalls, 0);

    await tester.tap(find.byKey(const Key('cache-clean-button')));
    await tester.pumpAndSettle();
    expect(find.text('确认清理'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
  });

  testWidgets('confirmation cleans only the selected categories',
      (tester) async {
    final cleaner = _FakeCacheCleaner(_scan);
    await _pumpPage(tester, cleaner);

    await tester.tap(
      find.byKey(const Key('cache-category-images')),
    );
    await tester.tap(
      find.byKey(const Key('cache-category-systemCache')),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('cache-clean-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('临时文件、空文件夹、孤立图片'), findsOneWidget);

    await tester.tap(find.text('清理'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(cleaner.cleanCalls, 1);
    expect(cleaner.cleanedCategories, {
      CacheCategory.images,
      CacheCategory.temp,
      CacheCategory.emptyDirs,
    });
    expect(cleaner.analyzeCalls, 2);
  });

  testWidgets('cleaning state prevents a second cleanup task', (tester) async {
    final cleaner = _FakeCacheCleaner(_scan)
      ..cleanCompleter = Completer<CacheCleanResult>();
    await _pumpPage(tester, cleaner);

    await tester.tap(find.byKey(const Key('cache-clean-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('清理'));
    await tester.pump();

    expect(cleaner.cleanCalls, 1);
    final button = tester.widget<ElevatedButton>(
      find.byKey(const Key('cache-clean-button')),
    );
    expect(button.onPressed, isNull);
    final refresh = tester.widget<IconButton>(
      find.byKey(const Key('cache-refresh')),
    );
    expect(refresh.onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.tap(find.byKey(const Key('cache-clean-button')));
    await tester.pump();
    expect(cleaner.cleanCalls, 1);

    cleaner.cleanCompleter!.complete(const CacheCleanResult(
      images: 0,
      temp: 1,
      systemCache: 0,
      emptyDirs: 0,
    ));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(cleaner.analyzeCalls, 2);
  });

  testWidgets(
      'post-clean analysis failure preserves the previous scan and retry',
      (tester) async {
    final cleaner = _FakeCacheCleaner(_scan);
    await _pumpPage(tester, cleaner);
    cleaner.nextAnalyzeError = StateError('scan failed');

    await tester.tap(find.byKey(const Key('cache-clean-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('清理'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(cleaner.cleanCalls, 1);
    expect(cleaner.analyzeCalls, 2);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('缓存分析失败，请重试'), findsNothing);
    expect(find.byKey(const Key('cache-refresh-error')), findsOneWidget);
    expect(find.text('刷新失败，仍显示上次扫描结果'), findsOneWidget);
    expect(find.byKey(const Key('cache-category-images')), findsOneWidget);
    expect(find.byKey(const Key('cache-last-analysis')), findsOneWidget);
    expect(tester.widget<PopScope>(find.byType(PopScope)).canPop, isTrue);
    final retry = tester.widget<TextButton>(
      find.byKey(const Key('cache-analysis-retry')),
    );
    expect(retry.onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('cache-analysis-retry')));
    await tester.pumpAndSettle();

    expect(cleaner.analyzeCalls, 3);
    expect(find.byKey(const Key('cache-refresh-error')), findsNothing);
    expect(find.byKey(const Key('cache-clean-button')), findsOneWidget);
  });

  testWidgets('scan progress shows the current phase and scanned file count',
      (tester) async {
    final cleaner = _FakeCacheCleaner(_scan)
      ..analyzeCompleter = Completer<CacheScanResult>();
    await tester.pumpWidget(MaterialApp(
      home: CacheCleanerPage(cleaner: cleaner),
    ));
    await tester.pump();

    expect(find.text('正在收集数据库图片引用'), findsOneWidget);
    expect(find.text('已扫描 0 个文件'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    cleaner.onProgress!(const CacheScanProgress(
      phase: CacheScanPhase.images,
      scannedFiles: 42,
    ));
    await tester.pump();

    expect(find.text('正在扫描图片'), findsOneWidget);
    expect(find.text('已扫描 42 个文件'), findsOneWidget);

    cleaner.analyzeCompleter!.complete(_scan);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cache-scan-progress')), findsNothing);
  });

  testWidgets('refresh cannot start a second analysis while one is running',
      (tester) async {
    final cleaner = _FakeCacheCleaner(_scan)
      ..analyzeCompleter = Completer<CacheScanResult>();
    await tester.pumpWidget(MaterialApp(
      home: CacheCleanerPage(cleaner: cleaner),
    ));
    await tester.pump();

    final refresh = tester.widget<IconButton>(
      find.byKey(const Key('cache-refresh')),
    );
    expect(refresh.onPressed, isNull);
    await tester.tap(find.byKey(const Key('cache-refresh')));
    await tester.pump();
    expect(cleaner.analyzeCalls, 1);

    cleaner.analyzeCompleter!.complete(_scan);
    await tester.pumpAndSettle();
    expect(cleaner.analyzeCalls, 1);

    cleaner.analyzeCompleter = null;
    await tester.tap(find.byKey(const Key('cache-refresh')));
    await tester.pumpAndSettle();
    expect(cleaner.analyzeCalls, 2);
  });

  testWidgets('progress and completion after dispose do not call setState',
      (tester) async {
    final completer = Completer<CacheScanResult>();
    final cleaner = _FakeCacheCleaner(_scan)..analyzeCompleter = completer;
    await tester.pumpWidget(MaterialApp(
      home: CacheCleanerPage(cleaner: cleaner),
    ));
    await tester.pump();
    final onProgress = cleaner.onProgress!;

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    onProgress(const CacheScanProgress(
      phase: CacheScanPhase.systemCache,
      scannedFiles: 10,
    ));
    completer.complete(_scan);
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('incomplete zero-result scan does not show successful empty hero',
      (tester) async {
    const incompleteEmpty = CacheScanResult(
      images: 0,
      imagesSize: 0,
      temp: 0,
      tempSize: 0,
      systemCache: 0,
      systemCacheSize: 0,
      emptyDirs: 0,
      scanFailures: 1,
    );
    final cleaner = _FakeCacheCleaner(incompleteEmpty);

    await _pumpPage(tester, cleaner);

    expect(find.text('没有需要清理的缓存'), findsNothing);
    expect(find.text('扫描不完整，无法确认缓存为空'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    final heroIcon = tester.widget<Icon>(
      find.byKey(const Key('cache-hero-icon')),
    );
    expect(heroIcon.icon, Icons.warning_amber_outlined);
  });

  testWidgets('category detail is read-only and uses current scan totals',
      (tester) async {
    final cleaner = _FakeCacheCleaner(_scan);
    await _pumpPage(tester, cleaner);

    final details = find.byKey(
      const Key('cache-category-details-images'),
    );
    await tester.ensureVisible(details);
    await tester.pumpAndSettle();
    await tester.tap(details);
    await tester.pumpAndSettle();

    final dialog = find.byKey(const Key('cache-category-detail-images'));
    expect(dialog, findsOneWidget);
    expect(
      find.descendant(of: dialog, matching: find.text('来源')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('数量与大小')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('2项  200 B')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('判定原因')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('风险与影响')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: dialog,
        matching: find.text(
          '扫描会收集数据库中的图片路径（包括软删除记录），未匹配且不属于头像保护规则的文件归入此类。',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.byType(Checkbox)),
      findsNothing,
    );

    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(cleaner.analyzeCalls, 1);
    expect(cleaner.cleanCalls, 0);
  });

  testWidgets('cleanup result remains visible after rescan and manual refresh',
      (tester) async {
    final cleaner = _FakeCacheCleaner(_scan);
    await _pumpPage(tester, cleaner);

    await tester.tap(find.byKey(const Key('cache-clean-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('清理'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    final result = find.byKey(const Key('cache-clean-result'));
    expect(result, findsOneWidget);
    expect(
      find.descendant(of: result, matching: find.text('上次清理结果')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: result,
        matching: find.textContaining('已清理 3 项'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('cache-refresh')));
    await tester.pumpAndSettle();

    expect(cleaner.analyzeCalls, 3);
    expect(result, findsOneWidget);
    expect(find.textContaining('已清理 3 项'), findsWidgets);
  });

  testWidgets('fatal refresh failure keeps the previous scan and selections',
      (tester) async {
    final cleaner = _FakeCacheCleaner(_scan);
    await _pumpPage(tester, cleaner);
    final lastAnalysis = tester
        .widget<Text>(
          find.byKey(const Key('cache-last-analysis')),
        )
        .data;
    final imagesBefore = tester
        .widget<Checkbox>(
          find.byType(Checkbox).last,
        )
        .value;

    cleaner.nextAnalyzeError = StateError('refresh failed');
    await tester.tap(find.byKey(const Key('cache-refresh')));
    await tester.pumpAndSettle();

    expect(cleaner.analyzeCalls, 2);
    expect(find.byKey(const Key('cache-refresh-error')), findsOneWidget);
    expect(find.text('缓存分析失败，请重试'), findsNothing);
    expect(find.byKey(const Key('cache-category-temp')), findsOneWidget);
    expect(find.byKey(const Key('cache-category-images')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('cache-last-analysis'))).data,
      lastAnalysis,
    );
    expect(tester.widget<Checkbox>(find.byType(Checkbox).last).value,
        imagesBefore);
    expect(find.byKey(const Key('cache-analysis-retry')), findsOneWidget);
  });

  testWidgets('category semantics include selection, count, and size',
      (tester) async {
    final cleaner = _FakeCacheCleaner(_scan);
    await _pumpPage(tester, cleaner);

    final data = tester
        .getSemantics(find.byKey(const Key('cache-category-temp-semantics')))
        .getSemanticsData();
    expect(data.label, contains('临时文件'));
    expect(data.label, contains('3项  300 B'));
    expect(data.flagsCollection.isChecked, CheckedState.isTrue);
    expect(data.hasAction(SemanticsAction.tap), isTrue);
  });

  testWidgets('320dp width and 2x text does not overflow category or detail',
      (tester) async {
    final cleaner = _FakeCacheCleaner(_scan);
    await _pumpPage(
      tester,
      cleaner,
      textScale: 2,
      surfaceSize: const Size(320, 800),
    );

    expect(tester.takeException(), isNull);
    final details = find.byKey(
      const Key('cache-category-details-systemCache'),
    );
    await tester.ensureVisible(details);
    await tester.pumpAndSettle();
    await tester.tap(details);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('cache-category-detail-systemCache')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
