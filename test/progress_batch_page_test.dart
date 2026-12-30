import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/progress/progress_pages.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _date = DateTime(2024, 6, 1);
MovieEpisode _episode(int seq) => MovieEpisode(
    id: 'episode-$seq',
    movieId: 'movie',
    episodeNo: seq,
    watchDate: seq == 1 ? _date : null,
    rating: seq == 1 ? 8 : null,
    createdAt: _date,
    updatedAt: _date);

class _BatchProvider extends AppProvider {
  List<MovieEpisode> items = [];
  Completer<void>? gate;
  bool fail = false;
  int adds = 0;
  int updates = 0;
  int loads = 0;
  @override
  Future<List<MovieEpisode>> getMovieEpisodes(String movieId) async {
    loads++;
    return List.of(items);
  }

  @override
  Future<void> addMovieEpisodesBatch(List<MovieEpisode> list) async {
    adds++;
    if (gate != null) await gate!.future;
    if (fail) throw StateError('batch failed');
    items.addAll(list);
  }

  @override
  Future<void> updateMovieEpisodesBatch(List<MovieEpisode> list) async {
    updates++;
    if (gate != null) await gate!.future;
    if (fail) throw StateError('batch failed');
    final byId = {for (final item in list) item.id: item};
    items = [for (final item in items) byId[item.id] ?? item];
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({'languageMode': 1});
    await UserPrefs.init();
  });

  Future<void> pumpPage(WidgetTester tester, _BatchProvider provider) async {
    await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
      value: provider,
      child: MaterialApp(
          home: ProgressListPage<MovieEpisode>(
              parentId: 'movie',
              parentTitle: 'Movie',
              config: ProgressConfig.movie)),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> waitForCall(WidgetTester tester, bool Function() called) async {
    for (var i = 0; i < 100 && !called(); i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(called(), isTrue);
    expect(find.text('正在批量处理…'), findsOneWidget);
  }

  testWidgets('9999 generation is guarded and skips existing episodes',
      (tester) async {
    final provider = _BatchProvider()
      ..items = [_episode(1)]
      ..gate = Completer<void>();
    addTearDown(provider.dispose);
    await pumpPage(tester, provider);
    await tester.tap(find.byTooltip('批量生成'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '9999');
    await tester.tap(find.text('完成'));
    await waitForCall(tester, () => provider.adds > 0);
    expect(provider.items.length, 1);
    final generationButton = tester.widget<IconButton>(find
        .ancestor(of: find.byTooltip('批量生成'), matching: find.byType(IconButton))
        .first);
    generationButton.onPressed!();
    await tester.pump(const Duration(milliseconds: 16));
    expect(provider.adds, 1);
    provider.gate!.complete();
    await tester.pumpAndSettle();
    expect(provider.items.length, 9999);
    expect(provider.items.map((e) => e.episodeNo).toSet().length, 9999);
    expect(provider.items.first.rating, 8);
    expect(provider.items.first.watchDate, _date);
    expect(provider.loads, 2);
    expect(find.text('正在批量处理…'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('batch clearing dates preserves completion and rating',
      (tester) async {
    final provider = _BatchProvider()
      ..items = [_episode(1).copyWith(watched: true), _episode(2)];
    addTearDown(provider.dispose);
    await pumpPage(tester, provider);
    await tester.longPress(find.text('第1集'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('全选'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('批量标记'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('清除观看日期'));
    await tester.pumpAndSettle();
    expect(provider.updates, 1);
    expect(provider.items.first.watched, isTrue);
    expect(provider.items.last.watched, isFalse);
    expect(provider.items.every((item) => item.watchDate == null), isTrue);
    expect(provider.items.first.rating, 8);
    expect(provider.loads, 2);
    expect(find.text('正在批量处理…'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final fail in [false, true]) {
    testWidgets('9999 batch marking keeps data and selection on failure=$fail',
        (tester) async {
      final provider = _BatchProvider()
        ..items = List.generate(9999, (i) => _episode(i + 1))
        ..gate = Completer<void>()
        ..fail = fail;
      addTearDown(provider.dispose);
      await pumpPage(tester, provider);
      expect(find.text('第9999集'), findsNothing);
      await tester.longPress(find.text('第1集'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('全选'));
      await tester.pumpAndSettle();
      expect(find.text('已选 9999 项'), findsOneWidget);
      await tester.tap(find.byTooltip('批量标记'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('标记为已观看（不记录时间）'));
      await waitForCall(tester, () => provider.updates > 0);
      expect(provider.loads, 1);
      expect(provider.updates, 1);
      provider.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('正在批量处理…'), findsNothing);
      expect(provider.items.every((e) => e.watched), !fail);
      expect(provider.items.first.rating, 8);
      expect(provider.items.first.watchDate, _date);
      expect(provider.items.last.watchDate, isNull);
      expect(provider.loads, fail ? 1 : 2);
      if (fail) {
        expect(find.text('已选 9999 项'), findsOneWidget);
        expect(find.textContaining('batch failed'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
      } else {
        expect(find.text('已选 9999 项'), findsNothing);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
