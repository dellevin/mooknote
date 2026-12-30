import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/models/progress_summary.dart';
import 'package:mooknote/pages/book/book_tab_page.dart';
import 'package:mooknote/pages/game/game_tab_page.dart';
import 'package:mooknote/pages/movies/movie_tab_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/book_list_item.dart';
import 'package:mooknote/widgets/fade_in_local_image.dart';
import 'package:mooknote/widgets/game_list_item.dart';
import 'package:mooknote/widgets/media_poster_cover.dart';
import 'package:mooknote/widgets/movie_list_item.dart';
import 'package:mooknote/widgets/year_grid_view.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _date = DateTime(2024, 6);
const _longTitle = '一个很长的作品名称，用来验证窄网格下的省略显示';

class _GridProvider extends AppProvider {
  _GridProvider(this.type, this.yearGrid, this.columns);

  final String type;
  final bool yearGrid;
  final int columns;
  bool titleVisible = true;
  bool progressVisible = false;
  bool ratingVisible = true;

  void setVisibility(bool title, bool progress, bool rating) {
    titleVisible = title;
    progressVisible = progress;
    ratingVisible = rating;
    notifyListeners();
  }

  @override
  int get mainTabIndex => ['movie', 'book', 'game'].indexOf(type);
  @override
  bool get movieWallMode => true;
  @override
  bool get bookshelfMode => true;
  @override
  bool get gameWallMode => true;
  @override
  int get movieLayoutStyle => yearGrid ? 3 : 0;
  @override
  int get bookLayoutStyle => yearGrid ? 2 : 0;
  @override
  int get gameLayoutStyle => yearGrid ? 3 : 0;
  @override
  int get movieGridCount => columns;
  @override
  int get bookGridCount => columns;
  @override
  int get gameGridCount => columns;
  @override
  bool get showMovieTitle => titleVisible;
  @override
  bool get showBookTitle => titleVisible;
  @override
  bool get showGameTitle => titleVisible;
  @override
  bool get showMovieProgress => progressVisible;
  @override
  bool get showBookProgress => progressVisible;
  @override
  bool get showGameProgress => progressVisible;
  @override
  bool get showMovieRating => ratingVisible;
  @override
  bool get showBookRating => ratingVisible;
  @override
  bool get showGameRating => ratingVisible;
  @override
  bool get showMovieCardDate => true;
  @override
  bool get showBookCardDate => true;
  @override
  bool get showGameCardDate => true;

  ProgressSummary? _progress(String id) => id == 'with-progress'
      ? const ProgressSummary(done: 128, total: 1200)
      : ProgressSummary.zero;

  @override
  ProgressSummary? movieProgressSummary(String movieId) => _progress(movieId);
  @override
  ProgressSummary? bookProgressSummary(String bookId) => _progress(bookId);
  @override
  ProgressSummary? gameProgressSummary(String gameId) => _progress(gameId);
  @override
  Future<void> loadMovieProgressSummaries(Iterable<String> movieIds) async {}
  @override
  Future<void> loadBookProgressSummaries(Iterable<String> bookIds) async {}
  @override
  Future<void> loadGameProgressSummaries(Iterable<String> gameIds) async {}

  @override
  Future<List<Movie>> loadMoviesPaged({
    String? status,
    String? category,
    required int offset,
    int sortMode = 0,
    int? limit,
  }) async =>
      [
        for (final id in ['with-progress', 'empty'])
          Movie(
              id: id,
              title: _longTitle,
              status: 'watching',
              rating: id == 'with-progress' ? 8.0 : null,
              releaseDate: _date,
              createdAt: _date,
              updatedAt: _date),
      ];

  @override
  Future<List<Book>> loadBooksPaged({
    String? status,
    String? category,
    required int offset,
    int sortMode = 0,
    int? limit,
  }) async =>
      [
        for (final id in ['with-progress', 'empty'])
          Book(
              id: id,
              title: _longTitle,
              status: 'reading',
              rating: id == 'with-progress' ? 8.0 : null,
              publishDate: _date,
              createdAt: _date,
              updatedAt: _date),
      ];

  @override
  Future<List<Game>> loadGamesPaged({
    String? status,
    required int offset,
    int sortMode = 0,
    int? limit,
  }) async =>
      [
        for (final id in ['with-progress', 'empty'])
          Game(
              id: id,
              title: _longTitle,
              status: 'playing',
              rating: id == 'with-progress' ? 8.0 : null,
              releaseDate: _date,
              createdAt: _date,
              updatedAt: _date),
      ];
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  for (final type in ['movie', 'book', 'game']) {
    for (final yearGrid in [false, true]) {
      for (final columns in [3, 4, 5]) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('$type year=$yearGrid columns=$columns textScale=$scale',
              (tester) async {
            await tester.binding.setSurfaceSize(const Size(360, 800));
            addTearDown(() => tester.binding.setSurfaceSize(null));
            final provider = _GridProvider(type, yearGrid, columns);
            addTearDown(provider.dispose);
            await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
              value: provider,
              child: MaterialApp(
                builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(textScaler: TextScaler.linear(scale)),
                    child: child!),
                home: Scaffold(
                  body: switch (type) {
                    'movie' => const MovieTabPage(),
                    'book' => const BookTabPage(),
                    _ => const GameTabPage(),
                  },
                ),
              ),
            ));
            await tester.pumpAndSettle();
            final cards = find.byType(switch (type) {
              'movie' => MovieListItem,
              'book' => BookListItem,
              _ => GameListItem,
            });
            expect(cards, findsNWidgets(2));
            final covers = find.descendant(
                of: cards, matching: find.byType(FadeInLocalImage));
            final baseline = tester.getSize(covers.first);
            expect(baseline.height, closeTo(baseline.width * 1.5, 0.01));
            final withoutProgress = tester.getSize(cards.first).height;
            provider.setVisibility(true, true, true);
            await tester.pumpAndSettle();
            expect(tester.getSize(cards.first).height, withoutProgress + 6);

            // 进度线移出封面后增加 6 像素；有/无进度数据混排仍对齐。
            for (final title in [true, false]) {
              for (final rating in [true, false]) {
                double? expectedHeight;
                for (final progress in [true, false]) {
                  provider.setVisibility(title, progress, rating);
                  await tester.pumpAndSettle();
                  expect(tester.takeException(), isNull);
                  expect(tester.getSize(covers.first), baseline);
                  expect(tester.getSize(covers.last), baseline);
                  expect(tester.getTopLeft(covers.first).dy,
                      tester.getTopLeft(covers.last).dy);
                  expect(
                      tester.getSize(cards.first), tester.getSize(cards.last));
                  expect(find.text('128/1200'),
                      progress ? findsOneWidget : findsNothing);
                  expect(find.text('0/0'), findsNothing);
                  expect(find.text('2024.06'), findsNWidgets(2));
                  expectedHeight ??= tester.getSize(cards.first).height - 6;
                  expect(tester.getSize(cards.first).height,
                      expectedHeight + (progress ? 6 : 0));
                  final coverRect = tester.getRect(covers.first);
                  final dateRect = tester.getRect(find.text('2024.06').first);
                  expect(dateRect.top, greaterThan(coverRect.top));
                  expect(dateRect.bottom, lessThan(coverRect.bottom));
                  final emptyCoverRect = tester.getRect(covers.last);
                  final emptyDateRect =
                      tester.getRect(find.text('2024.06').last);
                  expect(emptyDateRect.bottom,
                      closeTo(emptyCoverRect.bottom - 8, 0.01));
                  if (!progress) {
                    expect(
                        dateRect.bottom, closeTo(coverRect.bottom - 8, 0.01));
                  }
                  final indicators = find.descendant(
                      of: cards,
                      matching: find.byType(LinearProgressIndicator));
                  expect(indicators, progress ? findsOneWidget : findsNothing);
                  if (progress) {
                    final labelRect = tester.getRect(find.text('128/1200'));
                    expect(labelRect.top, greaterThan(coverRect.center.dy));
                    expect(dateRect.bottom, lessThan(labelRect.top));
                    expect(labelRect.bottom, lessThan(coverRect.bottom));
                    final barRect = tester.getRect(indicators);
                    expect(barRect.height, 3);
                    expect(barRect.width, closeTo(coverRect.width, 0.01));
                    expect(barRect.top, closeTo(coverRect.bottom + 3, 0.01));
                  }
                }
              }
            }
            await tester.pumpWidget(const SizedBox.shrink());
          });
        }
      }
    }
  }

  for (final summary in [
    null,
    ProgressSummary.zero,
    const ProgressSummary(done: 0, total: 24),
    const ProgressSummary(done: 8, total: 24),
    const ProgressSummary(done: 24, total: 24),
    const ProgressSummary(done: 30, total: 24),
  ]) {
    for (final showDate in [false, true]) {
      testWidgets(
          'cover overlays: progress=${summary?.done}/${summary?.total} '
          'date=$showDate', (tester) async {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 64,
                  child: MediaPosterCover(
                    progress: summary,
                    date: showDate ? _date : null,
                    child: const ColoredBox(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ));
        final hasProgress = summary != null && summary.total > 0;
        expect(find.text('2024.06'), showDate ? findsOneWidget : findsNothing);
        expect(find.byType(LinearProgressIndicator),
            hasProgress ? findsOneWidget : findsNothing);
        if (hasProgress) {
          expect(find.text('${summary.done}/${summary.total}'), findsOneWidget);
          final indicator = tester.widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator));
          expect(
              indicator.value, (summary.done / summary.total).clamp(0.0, 1.0));
          expect(indicator.minHeight, 3);
        } else {
          expect(find.text('0/0'), findsNothing);
        }
        if (showDate) {
          final coverRect = tester.getRect(find.byType(ClipRRect));
          final dateRect = tester.getRect(find.text('2024.06'));
          if (hasProgress) {
            final progressRect =
                tester.getRect(find.text('${summary.done}/${summary.total}'));
            expect(dateRect.bottom, lessThan(progressRect.top));
          } else {
            expect(dateRect.bottom, closeTo(coverRect.bottom - 8, 0.01));
          }
        }
        final clip = tester.widget<ClipRRect>(find.byType(ClipRRect));
        expect(clip.borderRadius, BorderRadius.circular(8));
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final (width, scale, done, total, sameRow) in [
    (64.0, 1.0, 8, 24, false),
    (160.0, 1.0, 8, 24, true),
    (160.0, 2.0, 8, 24, false),
    (280.0, 2.0, 8, 24, true),
    (160.0, 1.0, 128, 1200, false),
    (200.0, 1.0, 128, 1200, true),
    (200.0, 2.0, 128, 1200, false),
    (360.0, 2.0, 128, 1200, true),
  ]) {
    testWidgets('badges adapt: width=$width scale=$scale $done/$total',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: MediaPosterCover(
                  date: _date,
                  progress: ProgressSummary(done: done, total: total),
                  child: const ColoredBox(color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ));
      final dateRect = tester.getRect(find.text('2024.06'));
      final progressRect = tester.getRect(find.text('$done/$total'));
      final coverRect = tester.getRect(find.byType(ClipRRect));
      if (sameRow) {
        expect(dateRect.top, closeTo(progressRect.top, 0.01));
        expect(dateRect.right, lessThan(progressRect.left));
      } else {
        expect(dateRect.bottom, lessThan(progressRect.top));
      }
      expect(progressRect.bottom, closeTo(coverRect.bottom - 8, 0.01));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('year grid without media sizing preserves its old aspect ratio',
      (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: YearGridView<int>(
          items: const [2024, 0],
          yearOf: (year) => year == 0 ? null : year,
          controller: controller,
          fixedCrossAxisCount: 3,
          itemBuilder: (year) => SizedBox(key: ValueKey(year)),
        ),
      ),
    ));
    final size = tester.getSize(find.byKey(const ValueKey(2024)));
    expect(size.height, closeTo(size.width / 0.55, 0.01));
    expect(find.text('2024'), findsOneWidget);
    expect(find.text('其他'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
