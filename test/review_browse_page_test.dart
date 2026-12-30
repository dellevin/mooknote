import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/book/book_excerpt_detail_page.dart';
import 'package:mooknote/pages/book/book_review_detail_page.dart';
import 'package:mooknote/pages/movies/movie_review_detail_page.dart';
import 'package:mooknote/pages/reviews/review_browse_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/fade_in_local_image.dart';
import 'package:mooknote/widgets/image_grid_editor.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ReviewProvider extends AppProvider {
  final bool cloud;
  final bool hasWork;
  _ReviewProvider({this.cloud = false, this.hasWork = true});

  final movie = Movie.fromJson({
    'id': 'movie',
    'title': '关联影视',
    'poster_path': File('assets/png_notion/movie_empty.png').absolute.path,
  });
  final book = Book.fromJson({
    'id': 'book',
    'title': '关联书籍',
    'cover_path': File('assets/png_notion/book_empty.png').absolute.path,
  });
  final movieReviews = [
    for (final id in ['first', 'second'])
      MovieReview.fromJson({
        'id': id,
        'movie_id': 'movie',
        'content': '$id 影评正文',
      }),
  ];
  final bookReviews = [
    for (final id in ['first', 'second'])
      BookReview.fromJson({
        'id': id,
        'book_id': 'book',
        'content': '$id 书评正文',
      }),
  ];
  final excerpts = [
    for (final id in ['first', 'second'])
      BookExcerpt.fromJson({
        'id': id,
        'book_id': 'book',
        'content': '$id 书摘正文',
        'chapter': '$id 章节',
        'comment': '$id 感悟',
        'excerpt_at': '2026-12-01T00:00:00',
      }),
  ];

  @override
  bool get isCloudMovieMode => cloud;
  @override
  bool get isCloudBookMode => cloud;
  @override
  List<Movie> get movies => hasWork && !cloud ? [movie] : [];
  @override
  List<Book> get books => hasWork && !cloud ? [book] : [];
  @override
  Future<List<Movie>> cloudAllMovies(
          {String? status, String? category, String? keyword}) async =>
      hasWork ? [movie] : [];
  @override
  Future<List<Book>> cloudAllBooks({String? status}) async =>
      hasWork ? [book] : [];
  @override
  Future<Movie?> cloudMovieById(String id) async => hasWork ? movie : null;
  @override
  Future<List<MovieReview>> cloudAllMovieReviews() async => movieReviews;
  @override
  Future<List<MovieReview>> getAllMovieReviews() async => movieReviews;
  @override
  Future<List<BookReview>> getAllBookReviews() async => bookReviews;
  @override
  Future<List<BookExcerpt>> getAllBookExcerpts() async => excerpts;
  @override
  Future<List<MovieReview>> getMovieReviews(String id) async => movieReviews;
  @override
  Future<List<BookReview>> getBookReviews(String id) async => bookReviews;
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({'languageMode': 1});
    await UserPrefs.init();
  });

  for (final kind in ReviewBrowseKind.values) {
    testWidgets('$kind more menu contains display and date filtering',
        (tester) async {
      final provider = _ReviewProvider();
      addTearDown(provider.dispose);
      final firstDate = DateTime(2024, 6, 1);
      final secondDate = DateTime(2025, 6, 1);
      for (var i = 0; i < 2; i++) {
        final date = i == 0 ? firstDate : secondDate;
        provider.movieReviews[i] =
            provider.movieReviews[i].copyWith(reviewDate: date);
        provider.bookReviews[i] =
            provider.bookReviews[i].copyWith(reviewDate: date);
        provider.excerpts[i] =
            provider.excerpts[i].copyWith(createdAt: date);
      }
      final content = switch (kind) {
        ReviewBrowseKind.movieReview => '影评正文',
        ReviewBrowseKind.bookReview => '书评正文',
        ReviewBrowseKind.bookExcerpt => '书摘正文',
      };
      await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: MaterialApp(home: ReviewBrowsePage(kind: kind)),
      ));
      await tester.pumpAndSettle();
      final appBar = find.byType(AppBar);
      expect(find.descendant(of: appBar,
          matching: find.byIcon(Icons.date_range_outlined)), findsNothing);
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      expect(find.text('显示方式'), findsOneWidget);
      expect(find.text('筛选方式'), findsOneWidget);
      await tester.tap(find.text('显示方式'));
      await tester.pumpAndSettle();
      expect(find.text('瀑布流'), findsOneWidget);
      expect(find.text('列表'), findsOneWidget);
      await tester.tap(find.text('列表'));
      await tester.pumpAndSettle();
      expect(UserPrefs().reviewBrowseLayoutStyle, 1);

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('筛选方式'));
      await tester.pumpAndSettle();
      expect(find.text('筛选日期'), findsOneWidget);
      expect(find.text('开始日期'), findsOneWidget);
      expect(find.text('结束日期'), findsOneWidget);
      Navigator.of(tester.element(find.text('筛选日期'))).pop({
        'start': firstDate,
        'end': firstDate,
      });
      await tester.pumpAndSettle();
      expect(find.text('first $content'), findsOneWidget);
      expect(find.text('second $content'), findsNothing);

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('筛选方式'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('清除筛选'));
      await tester.pumpAndSettle();
      expect(find.text('first $content'), findsOneWidget);
      expect(find.text('second $content'), findsOneWidget);
      await tester.tap(find.byTooltip('搜索'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.more_vert), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final kind in ReviewBrowseKind.values) {
    for (final brightness in Brightness.values) {
      for (final size in [(320.0, 1.0), (390.0, 1.0), (390.0, 2.0)]) {
        testWidgets(
            'masonry $kind $brightness width=${size.$1} scale=${size.$2}',
            (tester) async {
          tester.view.physicalSize = Size(size.$1, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await UserPrefs().setReviewBrowseLayoutStyle(0);
          final provider = _ReviewProvider();
          addTearDown(provider.dispose);
          final longTitle = '这是一段很长的文字，用来检查卡片排版与截断。' * 12;
          provider.movieReviews[0] = provider.movieReviews[0].copyWith(
              content: longTitle,
              reviewer: longTitle,
              source: longTitle,
              images: [provider.movie.posterPath!]);
          provider.bookReviews[0] = provider.bookReviews[0].copyWith(
              content: longTitle,
              reviewer: longTitle,
              source: longTitle,
              images: [provider.book.coverPath!]);
          provider.excerpts[0] = provider.excerpts[0].copyWith(
              content: longTitle,
              chapter: '章节：$longTitle',
              comment: '感悟：$longTitle');

          await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: MaterialApp(
              theme: ThemeData(
                  colorScheme: ColorScheme.fromSeed(
                      seedColor: Colors.brown, brightness: brightness)),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(size.$2)),
                child: child!,
              ),
              home: ReviewBrowsePage(kind: kind),
            ),
          ));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byIcon(Icons.format_quote_rounded), findsNothing);
          if (kind == ReviewBrowseKind.bookReview) {
            final title = find.text('关联书籍').first;
            final metadata = find.text('短评').first;
            expect(tester.getTopLeft(metadata).dx, tester.getTopLeft(title).dx);
            expect(tester.getTopLeft(metadata).dy,
                greaterThanOrEqualTo(tester.getBottomLeft(title).dy));
          }
          final body = find.text(longTitle).first;
          final card = tester
              .widgetList<Material>(
                  find.ancestor(of: body, matching: find.byType(Material)))
              .firstWhere(
                  (material) => material.shape is RoundedRectangleBorder);
          expect((card.shape! as RoundedRectangleBorder).borderRadius,
              BorderRadius.circular(16));
          final cover = find.byWidgetPredicate((widget) =>
              widget is FadeInLocalImage &&
              widget.path ==
                  (kind == ReviewBrowseKind.movieReview
                      ? provider.movie.posterPath
                      : provider.book.coverPath));
          // 有配图的评论同时保留正文配图与顶部的作品封面。
          if (kind != ReviewBrowseKind.bookExcerpt) {
            expect(find.byType(ReviewImageThumb), findsWidgets);
          }
          expect(tester.getTopLeft(cover.first).dy,
              lessThan(tester.getTopLeft(body).dy));
          if (kind == ReviewBrowseKind.bookExcerpt) {
            final title = find.text('关联书籍').first;
            final chapter = find.text('章节：$longTitle');
            expect(tester.getTopLeft(title).dx,
                greaterThan(tester.getTopLeft(cover.first).dx));
            expect(tester.getTopLeft(chapter).dy,
                greaterThan(tester.getTopLeft(title).dy));
            expect(tester.getBottomLeft(chapter).dy,
                lessThan(tester.getTopLeft(body).dy));
          }
          await tester.drag(
              find.byType(Scrollable).first, const Offset(0, -700));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  for (final kind in ReviewBrowseKind.values) {
    for (final layout in [0, 1]) {
      for (final cloud in [false, true]) {
        testWidgets(
            '$kind layout=$layout cloud=$cloud opens exact record with cover',
            (tester) async {
          await UserPrefs().setReviewBrowseLayoutStyle(layout);
          final provider = _ReviewProvider(cloud: cloud);
          addTearDown(provider.dispose);
          await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: MaterialApp(home: ReviewBrowsePage(kind: kind)),
          ));
          await tester.pumpAndSettle();

          final isMovie = kind == ReviewBrowseKind.movieReview;
          final expectedCover =
              isMovie ? provider.movie.posterPath : provider.book.coverPath;
          final images = tester
              .widgetList<FadeInLocalImage>(find.byType(FadeInLocalImage));
          expect(images.length, 2);
          expect(images.every((image) => image.path == expectedCover), isTrue);

          final content = switch (kind) {
            ReviewBrowseKind.movieReview => 'second 影评正文',
            ReviewBrowseKind.bookReview => 'second 书评正文',
            ReviewBrowseKind.bookExcerpt => 'second 书摘正文',
          };
          await tester.tap(find.text(content));
          await tester.pumpAndSettle();

          switch (kind) {
            case ReviewBrowseKind.movieReview:
              final page = tester.widget<MovieReviewDetailPage>(
                  find.byType(MovieReviewDetailPage));
              expect(page.review.id, 'second');
              expect(page.movieId, 'movie');
            case ReviewBrowseKind.bookReview:
              final page = tester.widget<BookReviewDetailPage>(
                  find.byType(BookReviewDetailPage));
              expect(page.review.id, 'second');
              expect(page.bookId, 'book');
            case ReviewBrowseKind.bookExcerpt:
              final page = tester.widget<BookExcerptDetailPage>(
                  find.byType(BookExcerptDetailPage));
              expect(page.excerpt.id, 'second');
              expect(page.bookTitle, '关联书籍');
              expect(find.text('second 章节'), findsOneWidget);
              expect(find.text('second 感悟'), findsOneWidget);
              expect(find.text('2026.12.01'), findsOneWidget);
              expect(find.byType(TextField), findsNothing);
          }
          expect(tester.takeException(), isNull);

          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(find.text(content), findsOneWidget);
        });
      }
    }

    testWidgets('$kind still opens content when work is missing',
        (tester) async {
      final provider = _ReviewProvider(hasWork: false);
      addTearDown(provider.dispose);
      await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: MaterialApp(home: ReviewBrowsePage(kind: kind)),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(FadeInLocalImage), findsNothing);
      final content = switch (kind) {
        ReviewBrowseKind.movieReview => 'second 影评正文',
        ReviewBrowseKind.bookReview => 'second 书评正文',
        ReviewBrowseKind.bookExcerpt => 'second 书摘正文',
      };
      await tester.tap(find.text(content));
      await tester.pumpAndSettle();
      expect(
          find.text(switch (kind) {
            ReviewBrowseKind.movieReview => '影评详情',
            ReviewBrowseKind.bookReview => '书评详情',
            ReviewBrowseKind.bookExcerpt => '书摘详情',
          }),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
