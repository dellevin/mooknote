import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/data/character/movie_character_dao.dart';
import 'package:mooknote/data/detail_page/detail_page_design_dao.dart';
import 'package:mooknote/data/movie/movie_review_dao.dart';
import 'package:mooknote/data/person/movie_person_dao.dart';
import 'package:mooknote/data/person/person_dao.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/book/book_detail_page.dart';
import 'package:mooknote/pages/book/book_reviews_page.dart';
import 'package:mooknote/pages/character/character_list_page.dart';
import 'package:mooknote/pages/game/game_detail_page.dart';
import 'package:mooknote/pages/game/game_reviews_page.dart';
import 'package:mooknote/pages/movies/movie_detail_page.dart';
import 'package:mooknote/pages/movies/movie_reviews_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/character_preview_section.dart';
import 'package:mooknote/widgets/work_people_section.dart';
import 'package:mooknote/widgets/review_preview_section.dart';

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
  late Database db;
  late DetailPageDesignDao dao;
  final characterDao = MovieCharacterDao();
  final moviePersonDao = MoviePersonDao();
  final personDao = PersonDao();
  final reviewDao = MovieReviewDao();

  final createdAt = DateTime.utc(2026, 1, 1);

  Movie movie() => Movie(
        id: 'render-movie',
        title: 'Render Movie',
        directors: const ['HIDDEN_MOVIE_DIRECTOR'],
        writers: const ['HIDDEN_MOVIE_WRITER'],
        actors: const ['HIDDEN_MOVIE_ACTOR'],
        genres: const ['HIDDEN_MOVIE_GENRE'],
        summary: 'UNIQUE_MOVIE_SUMMARY_9F3C',
        status: 'want_to_watch',
        createdAt: createdAt,
        updatedAt: createdAt,
      );

  Book book() => Book(
        id: 'render-book',
        title: 'Render Book',
        authors: const ['HIDDEN_BOOK_AUTHOR'],
        translators: const ['HIDDEN_BOOK_TRANSLATOR'],
        publisher: 'HIDDEN_BOOK_PUBLISHER',
        isbn: 'HIDDEN_BOOK_ISBN',
        genres: const ['HIDDEN_BOOK_GENRE'],
        summary: 'UNIQUE_BOOK_SUMMARY_7D2A',
        status: 'want_to_read',
        createdAt: createdAt,
        updatedAt: createdAt,
      );

  Game game() => Game(
        id: 'render-game',
        title: 'Render Game',
        platforms: const ['HIDDEN_GAME_PLATFORM'],
        developer: const ['HIDDEN_GAME_DEVELOPER'],
        genres: const ['HIDDEN_GAME_GENRE'],
        summary: 'UNIQUE_GAME_SUMMARY_4B8E',
        status: 'want_to_play',
        createdAt: createdAt,
        updatedAt: createdAt,
      );

  Future<void> seedSummaryOnlyDesign(
    WidgetTester tester,
    String mediaType, {
    bool headerVisible = true,
    String headerStyle = DetailPageModuleStyle.standard,
    String contentLayout = DetailPageContentLayout.vertical,
    Set<String> visibleModules = const {DetailPageModuleId.summary},
    Map<String, String> moduleStyles = const {},
    Map<String, int> modulePreviewCounts = const {},
    Map<String, String> extraChildStyles = const {},
  }) async {
    final id = 'summary-only-$mediaType';
    final template = DetailPageDesign.template(
      id: id,
      mediaType: mediaType,
      name: id,
      style: DetailPageModuleStyle.standard,
      createdAt: createdAt,
    );
    final design = template.copyWith(
      contentLayout: contentLayout,
      modules: [
        for (final module in template.modules)
          module.copyWith(
            visible: visibleModules.contains(module.id) ||
                (headerVisible && module.id == DetailPageModuleId.header),
            style: module.id == DetailPageModuleId.header
                ? headerStyle
                : moduleStyles[module.id] ?? DetailPageModuleStyle.standard,
            previewCount: modulePreviewCounts[module.id],
            childStyles:
                module.id == DetailPageModuleId.extra ? extraChildStyles : null,
          ),
      ],
    );

    await tester.runAsync(() async {
      await dao.createDesign(design);
      await dao.setActiveDesign(mediaType, id);
    });
  }

  Future<void> seedCharacterAndPeopleData(
    WidgetTester tester, {
    int characterCount = 3,
    int personCount = 2,
  }) async {
    await tester.runAsync(() async {
      for (var index = 0; index < characterCount; index++) {
        await characterDao.insert(MovieCharacter(
          id: 'character-$index',
          movieId: 'render-movie',
          name: 'CHARACTER_$index',
          role: index == 0 ? '主角 / 侦探' : '配角',
          aliases: const ['别名'],
          tags: const ['剧情', '悬疑'],
          description: '这是一段较长的角色简介，用来检查窄屏卡片中的省略与换行。' * 2,
          sortOrder: index,
          createdAt: createdAt,
          updatedAt: createdAt,
        ));
      }
      for (var index = 0; index < personCount; index++) {
        await personDao.insertPerson(Person(
          id: 'person-$index',
          name: 'PERSON_$index',
          occupation: const ['演员'],
          createdAt: createdAt,
          updatedAt: createdAt,
        ));
        await moviePersonDao.insert(MoviePerson(
          id: 'movie-person-$index',
          movieId: 'render-movie',
          personId: 'person-$index',
          roleType: index == 0 ? 'director' : 'actor',
          characterName: index == 1 ? '剧中角色' : null,
          sortOrder: index,
        ));
      }
    });
  }

  Future<void> seedMovieReviews(WidgetTester tester, {int count = 3}) async {
    await tester.runAsync(() async {
      for (var index = 0; index < count; index++) {
        await reviewDao.insertReview(MovieReview(
          id: 'review-$index',
          movieId: 'render-movie',
          content: '这是一段用于检查影评样式的长评内容，包含多行文字与省略效果。' * 3,
          reviewer: 'REVIEWER_$index',
          reviewType: index == 0 ? 2 : 1,
          reviewDate: createdAt,
          createdAt: createdAt,
          updatedAt: createdAt,
        ));
      }
    });
  }

  Future<void> seedExtraTabData(WidgetTester tester) async {
    await tester.runAsync(() async {
      for (var index = 0; index < 3; index++) {
        await db.insert(
            'movie_episodes',
            MovieEpisode(
              id: 'episode-$index',
              movieId: 'render-movie',
              episodeNo: index + 1,
              title: 'EPISODE_$index',
              watched: index == 0,
              createdAt: createdAt,
              updatedAt: createdAt,
            ).toJson());
        await db.insert(
            'movie_posters',
            MoviePoster(
              id: 'poster-$index',
              movieId: 'render-movie',
              posterPath: '',
              sortOrder: index,
              createdAt: createdAt,
            ).toJson());
      }
    });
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

  Future<void> pumpUntilFound(WidgetTester tester, Finder finder) async {
    for (var attempt = 0; attempt < 100; attempt++) {
      await tester.pump(const Duration(milliseconds: 30));
      if (finder.evaluate().isNotEmpty) {
        await tester.pump(const Duration(milliseconds: 350));
        return;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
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
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
    fail('Timed out waiting for $finder to disappear');
  }

  void expectSummary(String summary) {
    expect(find.text(summary, findRichText: true), findsOneWidget);
  }

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('mooknote-detail-render-');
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
    SharedPreferences.setMockInitialValues({
      'detailReviewsMergedV1': true,
      'detailCharactersMergedV1': true,
    });
    await UserPrefs.init();
    db = await DatabaseHelper.instance.database;
    await db.delete('detail_page_designs');
    await db.delete('movie_characters');
    await db.delete('movie_people');
    await db.delete('book_people');
    await db.delete('game_people');
    await db.delete('people');
    await db.delete('movie_reviews');
    await db.delete('movie_episodes');
    await db.delete('movie_posters');
  });

  for (final mediaCase in [
    (
      type: DetailPageMediaType.movie,
      page: () => MovieDetailPage(movie: movie()),
      review: '影评'
    ),
    (
      type: DetailPageMediaType.book,
      page: () => BookDetailPage(book: book()),
      review: '书评'
    ),
    (
      type: DetailPageMediaType.game,
      page: () => GameDetailPage(game: game()),
      review: '游戏评价'
    ),
  ]) {
    for (final layout in [
      DetailPageContentLayout.tabs,
      DetailPageContentLayout.vertical
    ]) {
      testWidgets('${mediaCase.type} $layout avoids repeated module titles',
          (tester) async {
        await seedSummaryOnlyDesign(tester, mediaCase.type,
            headerVisible: false,
            contentLayout: layout,
            visibleModules: const {
              DetailPageModuleId.characters,
              DetailPageModuleId.people,
              DetailPageModuleId.reviews,
            });
        await pumpPage(tester, mediaCase.page());
        final isTabs = layout == DetailPageContentLayout.tabs;
        if (isTabs) {
          await pumpUntilFound(
              tester, find.byKey(ValueKey('${mediaCase.type}-content-tabs')));
        }
        await pumpUntilFound(tester, find.text('暂无角色'));
        expect(
            tester
                .widget<CharacterPreviewSection>(
                    find.byType(CharacterPreviewSection))
                .showTitle,
            !isTabs);
        if (isTabs) {
          for (final module in [
            (id: 'characters', title: '角色', empty: '暂无角色'),
            (id: 'people', title: '人物', empty: '暂无人物'),
            (
              id: 'reviews',
              title: mediaCase.review,
              empty: '暂无${mediaCase.review}'
            ),
          ]) {
            final tab = find
                .byKey(ValueKey('${mediaCase.type}-content-tab-${module.id}'));
            await tester.ensureVisible(tab);
            await tester.tap(tab);
            await pumpUntilFound(tester, find.text(module.empty));
            final panel = find.byKey(
                ValueKey('${mediaCase.type}-content-panel-${module.id}'));
            expect(
                find.descendant(of: panel, matching: find.text(module.title)),
                findsNothing);
            expect(find.descendant(of: panel, matching: find.text('查看全部')),
                module.id == 'people' ? findsNothing : findsOneWidget);
          }
        } else {
          await pumpUntilFound(tester, find.text('暂无人物'));
          await pumpUntilFound(tester, find.text('暂无${mediaCase.review}'));
          expect(find.text('角色'), findsOneWidget);
          expect(find.text('人物'), findsOneWidget);
          expect(find.text(mediaCase.review), findsOneWidget);
          expect(
              tester
                  .widget<WorkPeopleSection>(find.byType(WorkPeopleSection))
                  .showTitle,
              isTrue);
          expect(
              tester
                  .widget<ReviewPreviewSection>(
                      find.byType(ReviewPreviewSection))
                  .showTitle,
              isTrue);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final mediaCase in [
    (
      type: 'book',
      page: () => BookDetailPage(book: book()),
      title: '书评',
      destination: BookReviewsPage,
    ),
    (
      type: 'movie',
      page: () => MovieDetailPage(movie: movie()),
      title: '影评',
      destination: MovieReviewsPage,
    ),
    (
      type: 'game',
      page: () => GameDetailPage(game: game()),
      title: '游戏评价',
      destination: GameReviewsPage,
    ),
  ]) {
    for (final emptyEntry in [false, true]) {
      testWidgets('${mediaCase.type} reviews open on first visit without global '
          'work cache (empty entry=$emptyEntry)', (tester) async {
        await seedSummaryOnlyDesign(tester, mediaCase.type,
            headerVisible: false,
            visibleModules: const {DetailPageModuleId.reviews});
        await pumpPage(tester, mediaCase.page());
        await pumpUntilFound(tester, find.text('暂无${mediaCase.title}'));
        final provider = tester
            .element(find.byType(ReviewPreviewSection))
            .read<AppProvider>();
        expect(provider.books, isEmpty);
        expect(provider.movies, isEmpty);
        expect(provider.games, isEmpty);
        final entry =
            find.text(emptyEntry ? '暂无${mediaCase.title}' : mediaCase.title);
        await tester.ensureVisible(entry);
        await tester.tap(entry);
        await pumpUntilFound(tester, find.byType(mediaCase.destination));
        switch (mediaCase.type) {
          case 'book':
            expect(
                tester.widget<BookReviewsPage>(
                    find.byType(BookReviewsPage)).book.id,
                book().id);
          case 'movie':
            expect(
                tester.widget<MovieReviewsPage>(
                    find.byType(MovieReviewsPage)).movie.id,
                movie().id);
          case 'game':
            expect(
                tester.widget<GameReviewsPage>(
                    find.byType(GameReviewsPage)).game.id,
                game().id);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
    }
  }

  testWidgets('tab modules retain previews, counts and character management',
      (tester) async {
    await seedCharacterAndPeopleData(tester);
    await seedMovieReviews(tester);
    await seedSummaryOnlyDesign(tester, DetailPageMediaType.movie,
        headerVisible: false,
        contentLayout: DetailPageContentLayout.tabs,
        visibleModules: const {
          DetailPageModuleId.characters,
          DetailPageModuleId.people,
          DetailPageModuleId.reviews,
        },
        modulePreviewCounts: const {
          DetailPageModuleId.characters: 0,
          DetailPageModuleId.reviews: 0,
        });
    await pumpPage(tester, MovieDetailPage(movie: movie()));
    await pumpUntilFound(
        tester, find.byKey(const ValueKey('movie-content-tabs')));
    await pumpUntilFound(tester, find.text('CHARACTER_0'));
    expect(find.text('角色'), findsOneWidget); // 仅保留 Tab 名称。
    expect(find.text('共 3 个'), findsOneWidget);
    final action = find.text('查看全部');
    await tester.ensureVisible(action);
    await tester.tap(action);
    await pumpUntilFound(tester, find.byType(MovieCharactersPage));
    Navigator.of(tester.element(find.byType(MovieCharactersPage))).pop();
    await pumpUntilGone(tester, find.byType(MovieCharactersPage));
    await pumpUntilFound(
        tester, find.byKey(const ValueKey('movie-content-tabs')));

    await tester.tap(find.byKey(const ValueKey('movie-content-tab-people')));
    await pumpUntilFound(tester, find.text('PERSON_0'));
    expect(find.text('人物'), findsNothing);
    expect(find.text('PERSON_1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('movie-content-tab-reviews')));
    await pumpUntilFound(tester, find.text('REVIEWER_0'));
    expect(find.text('影评'), findsOneWidget);
    expect(find.text('共 3 条'), findsOneWidget);
    expect(find.text('查看全部'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('movie renders only summary content for active design',
      (tester) async {
    await seedSummaryOnlyDesign(tester, DetailPageMediaType.movie);
    await pumpPage(tester, MovieDetailPage(movie: movie()));

    await pumpUntilGone(tester, find.text('HIDDEN_MOVIE_DIRECTOR'));

    expectSummary('UNIQUE_MOVIE_SUMMARY_9F3C');
    expect(find.text('HIDDEN_MOVIE_DIRECTOR'), findsNothing);
    expect(find.text('HIDDEN_MOVIE_GENRE'), findsNothing);
    expect(find.text('HIDDEN_MOVIE_ACTOR'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('book renders only summary content for active design',
      (tester) async {
    await seedSummaryOnlyDesign(tester, DetailPageMediaType.book);
    await pumpPage(tester, BookDetailPage(book: book()));

    await pumpUntilGone(tester, find.text('HIDDEN_BOOK_AUTHOR'));

    expectSummary('UNIQUE_BOOK_SUMMARY_7D2A');
    expect(find.text('简介'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('custom-summary-title')),
      findsOneWidget,
    );
    expect(find.text('HIDDEN_BOOK_AUTHOR'), findsNothing);
    expect(find.text('HIDDEN_BOOK_GENRE'), findsNothing);
    expect(find.text('HIDDEN_BOOK_PUBLISHER'), findsNothing);
    expect(find.text('HIDDEN_BOOK_ISBN'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('game renders only summary content for active design',
      (tester) async {
    await seedSummaryOnlyDesign(tester, DetailPageMediaType.game);
    await pumpPage(tester, GameDetailPage(game: game()));

    await pumpUntilGone(tester, find.text('HIDDEN_GAME_DEVELOPER'));

    expectSummary('UNIQUE_GAME_SUMMARY_4B8E');
    expect(find.text('简介'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('custom-summary-title')),
      findsOneWidget,
    );
    expect(find.text('HIDDEN_GAME_DEVELOPER'), findsNothing);
    expect(find.text('HIDDEN_GAME_GENRE'), findsNothing);
    expect(find.text('HIDDEN_GAME_PLATFORM'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final mediaCase in [
    (
      mediaType: DetailPageMediaType.book,
      page: () => BookDetailPage(book: book().copyWith(summary: '')),
    ),
    (
      mediaType: DetailPageMediaType.game,
      page: () => GameDetailPage(game: game().copyWith(summary: '')),
    ),
  ]) {
    testWidgets(
        '${mediaCase.mediaType} empty custom summary has vertical space',
        (tester) async {
      await seedSummaryOnlyDesign(tester, mediaCase.mediaType);
      await pumpPage(tester, mediaCase.page());
      final empty = find.byKey(const ValueKey('custom-summary-empty'));
      await pumpUntilFound(tester, empty);

      expect(find.text('暂无简介'), findsOneWidget);
      expect(
        tester.widget<Padding>(empty).padding,
        const EdgeInsets.symmetric(vertical: 12),
      );
      expect(tester.takeException(), isNull);
    });
  }

  final metadataStyles = {
    DetailPageModuleId.credits: DetailPageModuleStyle.movieCreditsValues,
    DetailPageModuleId.genres: DetailPageModuleStyle.movieGenresValues,
    DetailPageModuleId.summary: DetailPageModuleStyle.movieSummaryValues,
  };
  for (final entry in metadataStyles.entries) {
    final moduleId = entry.key;
    for (final style in entry.value) {
      testWidgets('movie $moduleId renders $style metadata style',
          (tester) async {
        final isSummary = moduleId == DetailPageModuleId.summary;
        if (isSummary) {
          await tester.binding.setSurfaceSize(const Size(320, 640));
          addTearDown(() => tester.binding.setSurfaceSize(null));
        }
        await seedSummaryOnlyDesign(
          tester,
          DetailPageMediaType.movie,
          headerVisible: false,
          visibleModules: {moduleId},
          moduleStyles: {moduleId: style},
        );
        final testMovie = isSummary
            ? movie().copyWith(
                summary: '这是一段用于检查窄屏排版的影视简介，包含较长的文本内容。' * 8,
              )
            : movie();
        await pumpPage(tester, MovieDetailPage(movie: testMovie));
        final root = find.byKey(ValueKey('movie-$moduleId-$style'));
        await pumpUntilFound(tester, root);

        expect(root, findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  final characterPeopleStyles = {
    DetailPageModuleId.characters: DetailPageModuleStyle.movieCharacterValues,
    DetailPageModuleId.people: DetailPageModuleStyle.moviePeopleValues,
  };
  for (final entry in characterPeopleStyles.entries) {
    final moduleId = entry.key;
    for (final style in entry.value) {
      testWidgets('movie $moduleId renders $style layout with data',
          (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await seedCharacterAndPeopleData(tester);
        await seedSummaryOnlyDesign(
          tester,
          DetailPageMediaType.movie,
          headerVisible: false,
          visibleModules: {moduleId},
          moduleStyles: {moduleId: style},
        );
        await pumpPage(tester, MovieDetailPage(movie: movie()));

        final root = find.byKey(ValueKey('movie-$moduleId-$style'));
        final firstName = moduleId == DetailPageModuleId.characters
            ? 'CHARACTER_0'
            : 'PERSON_0';
        await pumpUntilFound(
          tester,
          find.textContaining(firstName, findRichText: true),
        );

        expect(root, findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final mediaCase in [
    (
      mediaType: DetailPageMediaType.movie,
      page: () => MovieDetailPage(movie: movie()),
      workId: 'render-movie',
      roleType: 'director',
    ),
    (
      mediaType: DetailPageMediaType.book,
      page: () => BookDetailPage(book: book()),
      workId: 'render-book',
      roleType: 'author',
    ),
    (
      mediaType: DetailPageMediaType.game,
      page: () => GameDetailPage(game: game()),
      workId: 'render-game',
      roleType: 'developer',
    ),
  ]) {
    testWidgets('${mediaCase.mediaType} renders associated people as posters',
        (tester) async {
      final personId = '${mediaCase.mediaType}-poster-person';
      await tester.runAsync(() async {
        await personDao.insertPerson(Person(
          id: personId,
          name: 'POSTER_PERSON_${mediaCase.mediaType}',
          occupation: const ['创作者'],
          createdAt: createdAt,
          updatedAt: createdAt,
        ));
        switch (mediaCase.mediaType) {
          case DetailPageMediaType.movie:
            await moviePersonDao.insert(MoviePerson(
              id: 'poster-relation-movie',
              movieId: mediaCase.workId,
              personId: personId,
              roleType: mediaCase.roleType,
            ));
          case DetailPageMediaType.book:
            await db.insert(
              'book_people',
              BookPerson(
                id: 'poster-relation-book',
                bookId: mediaCase.workId,
                personId: personId,
                roleType: mediaCase.roleType,
              ).toJson(),
            );
          case DetailPageMediaType.game:
            await db.insert(
              'game_people',
              GamePerson(
                id: 'poster-relation-game',
                gameId: mediaCase.workId,
                personId: personId,
                roleType: mediaCase.roleType,
              ).toJson(),
            );
        }
      });
      await seedSummaryOnlyDesign(
        tester,
        mediaCase.mediaType,
        headerVisible: false,
        visibleModules: const {DetailPageModuleId.people},
        moduleStyles: const {
          DetailPageModuleId.people: DetailPageModuleStyle.personPoster,
        },
      );
      await pumpPage(tester, mediaCase.page());
      final poster = find.byKey(ValueKey('work-person-poster-$personId'));
      await pumpUntilFound(tester, poster);

      expect(
        find.byKey(const ValueKey('work-people-poster-scroll')),
        findsOneWidget,
      );
      expect(tester.getSize(poster), const Size(122, 176));
      expect(find.text('POSTER_PERSON_${mediaCase.mediaType}'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final count in [1, 0]) {
    testWidgets('movie character preview count $count limits visible items',
        (tester) async {
      await seedCharacterAndPeopleData(tester);
      await seedSummaryOnlyDesign(
        tester,
        DetailPageMediaType.movie,
        headerVisible: false,
        visibleModules: const {DetailPageModuleId.characters},
        moduleStyles: const {
          DetailPageModuleId.characters: DetailPageModuleStyle.list,
        },
        modulePreviewCounts: {DetailPageModuleId.characters: count},
      );
      await pumpPage(tester, MovieDetailPage(movie: movie()));
      await pumpUntilFound(tester, find.text('CHARACTER_0'));

      expect(
          find.text('CHARACTER_1'), count == 0 ? findsOneWidget : findsNothing);
      expect(
          find.text('CHARACTER_2'), count == 0 ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final moduleId in [
    DetailPageModuleId.characters,
    DetailPageModuleId.people,
  ]) {
    testWidgets('$moduleId all mode shows four then expands remaining items',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await seedCharacterAndPeopleData(
        tester,
        characterCount: 12,
        personCount: 12,
      );
      await seedSummaryOnlyDesign(
        tester,
        DetailPageMediaType.movie,
        headerVisible: false,
        visibleModules: {moduleId},
        moduleStyles: {moduleId: DetailPageModuleStyle.list},
        modulePreviewCounts: {moduleId: 0},
      );
      await pumpPage(tester, MovieDetailPage(movie: movie()));
      final prefix =
          moduleId == DetailPageModuleId.characters ? 'CHARACTER' : 'PERSON';
      await pumpUntilFound(tester, find.text('${prefix}_0'));

      expect(find.text('${prefix}_3'), findsOneWidget);
      expect(find.text('${prefix}_4'), findsNothing);
      expect(find.text('${prefix}_5'), findsNothing);

      final expand = find.byKey(ValueKey('movie-$moduleId-expand'));
      expect(expand, findsOneWidget);
      await tester.ensureVisible(expand);
      await tester.pumpAndSettle();
      await tester.tap(expand);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('${prefix}_4'), findsOneWidget);
      expect(find.text('${prefix}_5'), findsOneWidget);

      await tester.ensureVisible(expand);
      await tester.pumpAndSettle();
      tester.widget<TextButton>(expand).onPressed!();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('${prefix}_4'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$moduleId limited count ten has no expand button',
        (tester) async {
      await seedCharacterAndPeopleData(
        tester,
        characterCount: 12,
        personCount: 12,
      );
      await seedSummaryOnlyDesign(
        tester,
        DetailPageMediaType.movie,
        headerVisible: false,
        visibleModules: {moduleId},
        moduleStyles: {moduleId: DetailPageModuleStyle.list},
        modulePreviewCounts: {moduleId: 10},
      );
      await pumpPage(tester, MovieDetailPage(movie: movie()));
      final prefix =
          moduleId == DetailPageModuleId.characters ? 'CHARACTER' : 'PERSON';
      await pumpUntilFound(tester, find.text('${prefix}_0'));

      expect(find.text('${prefix}_9'), findsOneWidget);
      expect(find.text('${prefix}_10'), findsNothing);
      expect(
        find.byKey(ValueKey('movie-$moduleId-expand')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final moduleId in [
    DetailPageModuleId.characters,
    DetailPageModuleId.people,
  ]) {
    testWidgets('$moduleId horizontal expand text is revealed at the end',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await seedCharacterAndPeopleData(
        tester,
        characterCount: 5,
        personCount: 5,
      );
      await seedSummaryOnlyDesign(
        tester,
        DetailPageMediaType.movie,
        headerVisible: false,
        visibleModules: {moduleId},
        moduleStyles: {moduleId: DetailPageModuleStyle.standard},
        modulePreviewCounts: {moduleId: 0},
      );
      await pumpPage(tester, MovieDetailPage(movie: movie()));
      final prefix =
          moduleId == DetailPageModuleId.characters ? 'CHARACTER' : 'PERSON';
      await pumpUntilFound(tester, find.text('${prefix}_0'));

      final scroll = find.byKey(
        ValueKey('movie-$moduleId-horizontal-scroll'),
      );
      final expand = find.byKey(ValueKey('movie-$moduleId-expand'));
      await tester.scrollUntilVisible(
        expand,
        200,
        scrollable: find.descendant(
          of: scroll,
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pump();

      expect(
        find.descendant(of: scroll, matching: expand),
        findsOneWidget,
      );

      await tester.tap(expand);
      await tester.pump();
      await tester.scrollUntilVisible(
        expand,
        200,
        scrollable: find.descendant(
          of: scroll,
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pump();
      expect(
        find.descendant(
          of: expand,
          matching: find.text('收'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final style in DetailPageModuleStyle.movieReviewValues) {
    testWidgets('movie reviews renders $style layout with data',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await seedMovieReviews(tester);
      await seedSummaryOnlyDesign(
        tester,
        DetailPageMediaType.movie,
        headerVisible: false,
        visibleModules: const {DetailPageModuleId.reviews},
        moduleStyles: {DetailPageModuleId.reviews: style},
      );
      await pumpPage(tester, MovieDetailPage(movie: movie()));
      await pumpUntilFound(tester, find.text('REVIEWER_0'));

      expect(
        find.byKey(ValueKey('movie-reviews-$style')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('movie reviews all mode shows four then expands remaining',
      (tester) async {
    await seedMovieReviews(tester, count: 8);
    await seedSummaryOnlyDesign(
      tester,
      DetailPageMediaType.movie,
      headerVisible: false,
      visibleModules: const {DetailPageModuleId.reviews},
      moduleStyles: const {
        DetailPageModuleId.reviews: DetailPageModuleStyle.standard,
      },
      modulePreviewCounts: const {DetailPageModuleId.reviews: 0},
    );
    await pumpPage(tester, MovieDetailPage(movie: movie()));
    await pumpUntilFound(tester, find.text('REVIEWER_0'));

    expect(find.text('REVIEWER_3'), findsOneWidget);
    expect(find.text('REVIEWER_4'), findsNothing);
    expect(find.text('REVIEWER_5'), findsNothing);

    final expand = find.byKey(const ValueKey('movie-reviews-expand'));
    await tester.ensureVisible(expand);
    await tester.tap(expand);
    await tester.pump();

    expect(find.text('REVIEWER_4'), findsOneWidget);
    expect(find.text('REVIEWER_5'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('movie reviews limited count hides remaining without expand',
      (tester) async {
    await seedMovieReviews(tester, count: 8);
    await seedSummaryOnlyDesign(
      tester,
      DetailPageMediaType.movie,
      headerVisible: false,
      visibleModules: const {DetailPageModuleId.reviews},
      moduleStyles: const {
        DetailPageModuleId.reviews: DetailPageModuleStyle.standard,
      },
      modulePreviewCounts: const {DetailPageModuleId.reviews: 5},
    );
    await pumpPage(tester, MovieDetailPage(movie: movie()));
    await pumpUntilFound(tester, find.text('REVIEWER_0'));

    expect(find.text('REVIEWER_4'), findsOneWidget);
    expect(find.text('REVIEWER_5'), findsNothing);
    expect(
      find.byKey(const ValueKey('movie-reviews-expand')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  for (final style in DetailPageModuleStyle.movieProgressValues) {
    testWidgets('movie progress tab renders $style with episodes',
        (tester) async {
      await seedExtraTabData(tester);
      await seedSummaryOnlyDesign(
        tester,
        DetailPageMediaType.movie,
        headerVisible: false,
        contentLayout: DetailPageContentLayout.tabs,
        visibleModules: const {DetailPageModuleId.extra},
        extraChildStyles: {'progress': style},
      );
      await pumpPage(tester, MovieDetailPage(movie: movie()));
      await pumpUntilFound(
        tester,
        find.byKey(const ValueKey('movie-episode-episode-0')),
      );

      expect(
        find.byKey(const ValueKey('movie-content-tab-progress')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('movie-content-tab-posters')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('movie-content-tab-extra')),
        findsNothing,
      );
      expect(find.byKey(ValueKey('movie-progress-$style')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final style in DetailPageModuleStyle.moviePosterValues) {
    testWidgets('movie posters tab renders $style with posters',
        (tester) async {
      await seedExtraTabData(tester);
      await seedSummaryOnlyDesign(
        tester,
        DetailPageMediaType.movie,
        headerVisible: false,
        contentLayout: DetailPageContentLayout.tabs,
        visibleModules: const {DetailPageModuleId.extra},
        extraChildStyles: {'posters': style},
      );
      await pumpPage(tester, MovieDetailPage(movie: movie()));
      await pumpUntilFound(
        tester,
        find.byKey(const ValueKey('movie-content-tab-posters')),
      );
      await tester.tap(
        find.byKey(const ValueKey('movie-content-tab-posters')),
      );
      await pumpUntilFound(
        tester,
        find.byKey(const ValueKey('movie-poster-poster-0')),
      );

      expect(find.byKey(ValueKey('movie-posters-$style')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('director focus expands and collapses secondary credits',
      (tester) async {
    const actors = [
      'Actor One',
      'Actor Two',
      'Actor Three',
      'Actor Four',
      'Actor Five',
      'Actor Six',
    ];
    await seedSummaryOnlyDesign(
      tester,
      DetailPageMediaType.movie,
      headerVisible: false,
      visibleModules: const {DetailPageModuleId.credits},
      moduleStyles: const {
        DetailPageModuleId.credits: DetailPageModuleStyle.focus,
      },
    );
    await pumpPage(
      tester,
      MovieDetailPage(
        movie: movie().copyWith(actors: actors),
      ),
    );
    final text = find.text(actors.join('，'));
    await pumpUntilFound(
      tester,
      find.byKey(const ValueKey('movie-credits-focus')),
    );
    await pumpUntilFound(tester, text);

    expect(tester.widget<Text>(text).maxLines, 2);
    final expand = find.byKey(const ValueKey('movie-credits-expand'));
    await tester.ensureVisible(expand);
    await tester.tap(expand);
    await tester.pump();

    expect(tester.widget<Text>(text).maxLines, isNull);
    expect(find.text('收起'), findsOneWidget);

    await tester.tap(expand);
    await tester.pump();
    expect(tester.widget<Text>(text).maxLines, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expandable summary expands and collapses long text',
      (tester) async {
    final longSummary = '这是一段用于测试简介展开与收起的长文本内容。' * 20;
    await seedSummaryOnlyDesign(
      tester,
      DetailPageMediaType.movie,
      headerVisible: false,
      visibleModules: const {DetailPageModuleId.summary},
      moduleStyles: const {
        DetailPageModuleId.summary: DetailPageModuleStyle.expandable,
      },
    );
    await pumpPage(
      tester,
      MovieDetailPage(movie: movie().copyWith(summary: longSummary)),
    );
    await pumpUntilFound(
      tester,
      find.byKey(const ValueKey('movie-summary-expandable')),
    );

    final collapsed = find.byKey(
      const ValueKey('movie-summary-collapsed'),
    );
    expect(collapsed, findsOneWidget);
    expect(tester.widget<Text>(collapsed).maxLines, 4);

    final expand = find.byKey(const ValueKey('movie-summary-expand'));
    await tester.ensureVisible(expand);
    await tester.tap(expand);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(
        find.byKey(const ValueKey('movie-summary-expanded')), findsOneWidget);
    expect(find.text('收起'), findsOneWidget);

    await tester.ensureVisible(expand);
    await tester.tap(expand);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(collapsed, findsOneWidget);
    expect(tester.widget<Text>(collapsed).maxLines, 4);
    expect(tester.takeException(), isNull);
  });

  testWidgets('movie groups credits, genres, and summary in Details tab',
      (tester) async {
    await seedSummaryOnlyDesign(
      tester,
      DetailPageMediaType.movie,
      contentLayout: DetailPageContentLayout.tabs,
      visibleModules: const {
        DetailPageModuleId.credits,
        DetailPageModuleId.summary,
        DetailPageModuleId.genres,
        DetailPageModuleId.characters,
      },
    );
    await pumpPage(tester, MovieDetailPage(movie: movie()));
    await pumpUntilFound(
        tester, find.byKey(const ValueKey('movie-content-tabs')));

    expect(
      find.byKey(const ValueKey('movie-content-tab-detail')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('movie-content-tab-characters')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('movie-content-tab-summary')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('movie-content-tab-genres')),
      findsNothing,
    );
    expect(find.text('HIDDEN_MOVIE_DIRECTOR'), findsOneWidget);
    expect(find.text('HIDDEN_MOVIE_GENRE'), findsOneWidget);
    expectSummary('UNIQUE_MOVIE_SUMMARY_9F3C');

    await tester
        .tap(find.byKey(const ValueKey('movie-content-tab-characters')));
    await tester.pumpAndSettle();

    expect(find.text('HIDDEN_MOVIE_DIRECTOR'), findsNothing);
    expect(find.text('HIDDEN_MOVIE_GENRE'), findsNothing);
    expect(
      find.text('UNIQUE_MOVIE_SUMMARY_9F3C', findRichText: true),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('movie-content-tab-detail')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('movie-content-panel-detail')),
      findsOneWidget,
    );
    expect(find.text('HIDDEN_MOVIE_DIRECTOR'), findsOneWidget);
    expect(find.text('HIDDEN_MOVIE_GENRE'), findsOneWidget);
    expectSummary('UNIQUE_MOVIE_SUMMARY_9F3C');
    expect(tester.takeException(), isNull);
  });

  for (final mediaCase in [
    (
      mediaType: DetailPageMediaType.book,
      page: () => BookDetailPage(book: book()),
      prefix: 'book',
      extraTabs: const ['progress', 'excerpts'],
    ),
    (
      mediaType: DetailPageMediaType.game,
      page: () => GameDetailPage(game: game()),
      prefix: 'game',
      extraTabs: const ['progress', 'screenshots'],
    ),
  ]) {
    testWidgets('${mediaCase.mediaType} groups details and splits extra tabs',
        (tester) async {
      await seedSummaryOnlyDesign(
        tester,
        mediaCase.mediaType,
        contentLayout: DetailPageContentLayout.tabs,
        visibleModules: const {
          DetailPageModuleId.credits,
          DetailPageModuleId.genres,
          DetailPageModuleId.summary,
          DetailPageModuleId.extra,
        },
      );
      await pumpPage(tester, mediaCase.page());
      final detailTab = find.byKey(
        ValueKey('${mediaCase.prefix}-content-tab-detail'),
      );
      await pumpUntilFound(tester, detailTab);

      expect(detailTab, findsOneWidget);
      expect(
        find.byKey(ValueKey('${mediaCase.prefix}-content-tab-credits')),
        findsNothing,
      );
      expect(
        find.byKey(ValueKey('${mediaCase.prefix}-content-tab-genres')),
        findsNothing,
      );
      for (final id in mediaCase.extraTabs) {
        expect(
          find.byKey(ValueKey('${mediaCase.prefix}-content-tab-$id')),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final mediaCase in [
    (
      mediaType: DetailPageMediaType.book,
      style: DetailPageModuleStyle.minimal,
      key: const ValueKey('book-extra-entry-minimal'),
      page: () => BookDetailPage(book: book()),
    ),
    (
      mediaType: DetailPageMediaType.game,
      style: DetailPageModuleStyle.outline,
      key: const ValueKey('game-extra-entry-outline'),
      page: () => GameDetailPage(game: game()),
    ),
  ]) {
    testWidgets('${mediaCase.mediaType} applies the selected extra-entry style',
        (tester) async {
      await seedSummaryOnlyDesign(
        tester,
        mediaCase.mediaType,
        visibleModules: const {DetailPageModuleId.extra},
        moduleStyles: {DetailPageModuleId.extra: mediaCase.style},
      );
      await pumpPage(tester, mediaCase.page());
      await pumpUntilFound(tester, find.byKey(mediaCase.key));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();

      expect(find.byKey(mediaCase.key), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('book renders configured metadata and summary styles',
      (tester) async {
    await seedSummaryOnlyDesign(
      tester,
      DetailPageMediaType.book,
      visibleModules: const {
        DetailPageModuleId.credits,
        DetailPageModuleId.summary,
      },
      moduleStyles: const {
        DetailPageModuleId.credits: DetailPageModuleStyle.card,
        DetailPageModuleId.summary: DetailPageModuleStyle.reading,
      },
    );
    await pumpPage(tester, BookDetailPage(book: book()));
    await pumpUntilFound(
      tester,
      find.byKey(const ValueKey('book-credits-card')),
    );

    expect(find.byKey(const ValueKey('book-credits-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('book-summary-reading')), findsOneWidget);
    expect(find.text('简介'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('book colorful metadata uses distinct tag colors',
      (tester) async {
    await seedSummaryOnlyDesign(
      tester,
      DetailPageMediaType.book,
      headerVisible: false,
      visibleModules: const {DetailPageModuleId.credits},
      moduleStyles: const {
        DetailPageModuleId.credits: DetailPageModuleStyle.douban,
      },
    );
    await pumpPage(tester, BookDetailPage(book: book()));
    await pumpUntilFound(
      tester,
      find.byKey(const ValueKey('custom-metadata-tag-1')),
    );

    final tagColors = <Color?>{
      for (var index = 0; index < 4; index++)
        (tester
                .widget<Container>(find.byKey(
                  ValueKey('custom-metadata-tag-$index'),
                ))
                .decoration as BoxDecoration)
            .color,
    };
    expect(tagColors.length, greaterThan(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('book grouped metadata fills two equal-width columns',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await seedSummaryOnlyDesign(
      tester,
      DetailPageMediaType.book,
      headerVisible: false,
      visibleModules: const {DetailPageModuleId.credits},
      moduleStyles: const {
        DetailPageModuleId.credits: DetailPageModuleStyle.card,
      },
    );
    await pumpPage(tester, BookDetailPage(book: book()));
    await pumpUntilFound(
      tester,
      find.byKey(const ValueKey('custom-metadata-card-1')),
    );

    final cards = find.byKey(const ValueKey('custom-metadata-cards'));
    final first = find.byKey(const ValueKey('custom-metadata-card-0'));
    final second = find.byKey(const ValueKey('custom-metadata-card-1'));
    final availableWidth = tester.getSize(cards).width;
    final firstWidth = tester.getSize(first).width;
    final secondWidth = tester.getSize(second).width;

    expect(firstWidth, moreOrLessEquals(secondWidth));
    expect(firstWidth * 2 + 10, moreOrLessEquals(availableWidth));
    expect(tester.getTopLeft(first).dy, tester.getTopLeft(second).dy);
    expect(tester.takeException(), isNull);
  });

  testWidgets('game renders configured metadata and summary styles',
      (tester) async {
    await seedSummaryOnlyDesign(
      tester,
      DetailPageMediaType.game,
      visibleModules: const {
        DetailPageModuleId.genres,
        DetailPageModuleId.summary,
      },
      moduleStyles: const {
        DetailPageModuleId.genres: DetailPageModuleStyle.iconTags,
        DetailPageModuleId.summary: DetailPageModuleStyle.outline,
      },
    );
    await pumpPage(tester, GameDetailPage(game: game()));
    await pumpUntilFound(
      tester,
      find.byKey(const ValueKey('game-genres-icon_tags')),
    );

    expect(
      find.byKey(const ValueKey('game-genres-icon_tags')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('game-summary-outline')), findsOneWidget);
    expect(find.text('简介'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final mediaCase in [
    (
      mediaType: DetailPageMediaType.book,
      page: () => BookDetailPage(book: book()),
      headerKey: const ValueKey('book-header-immersive'),
      surfaceKey: const ValueKey('book-immersive-content-surface'),
      tabKey: const ValueKey('book-content-tab-detail'),
    ),
    (
      mediaType: DetailPageMediaType.game,
      page: () => GameDetailPage(game: game()),
      headerKey: const ValueKey('game-header-immersive'),
      surfaceKey: const ValueKey('game-immersive-content-surface'),
      tabKey: const ValueKey('game-content-tab-detail'),
    ),
  ]) {
    testWidgets(
        '${mediaCase.mediaType} immersive header keeps a normal content surface',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await seedSummaryOnlyDesign(
        tester,
        mediaCase.mediaType,
        headerStyle: DetailPageModuleStyle.immersive,
        contentLayout: DetailPageContentLayout.tabs,
        visibleModules: const {
          DetailPageModuleId.credits,
          DetailPageModuleId.genres,
          DetailPageModuleId.summary,
        },
      );
      await pumpPage(tester, mediaCase.page());
      await pumpUntilFound(tester, find.byKey(mediaCase.headerKey));

      expect(find.byKey(mediaCase.headerKey), findsOneWidget);
      expect(find.byKey(mediaCase.surfaceKey), findsOneWidget);
      expect(find.byKey(mediaCase.tabKey), findsOneWidget);
      final surface =
          tester.widget<Container>(find.byKey(mediaCase.surfaceKey));
      final decoration = surface.decoration! as BoxDecoration;
      expect(
        decoration.color,
        Theme.of(tester.element(find.byKey(mediaCase.surfaceKey)))
            .colorScheme
            .surface,
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final mediaCase in [
    (
      mediaType: DetailPageMediaType.movie,
      page: () => MovieDetailPage(movie: movie()),
      headerKey: const ValueKey('movie-header-magazine'),
      coverKey: const ValueKey('movie-magazine-cover'),
    ),
    (
      mediaType: DetailPageMediaType.book,
      page: () => BookDetailPage(book: book()),
      headerKey: const ValueKey('book-header-magazine'),
      coverKey: const ValueKey('book-magazine-cover'),
    ),
    (
      mediaType: DetailPageMediaType.game,
      page: () => GameDetailPage(game: game()),
      headerKey: const ValueKey('game-header-magazine'),
      coverKey: const ValueKey('game-magazine-cover'),
    ),
  ]) {
    testWidgets('${mediaCase.mediaType} uses unified magazine dimensions',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await seedSummaryOnlyDesign(
        tester,
        mediaCase.mediaType,
        headerStyle: DetailPageModuleStyle.magazine,
      );
      await pumpPage(tester, mediaCase.page());
      await pumpUntilFound(tester, find.byKey(mediaCase.headerKey));

      expect(
        tester.getSize(find.byKey(mediaCase.headerKey)).height,
        430,
      );
      expect(
        tester.getSize(find.byKey(mediaCase.coverKey)),
        const Size(142, 232),
      );
      expect(tester.takeException(), isNull);
    });
  }

  final hiddenHeaderCases = <({
    String mediaType,
    String title,
    String hiddenText,
    Widget Function() page,
  })>[
    (
      mediaType: DetailPageMediaType.movie,
      title: 'Render Movie',
      hiddenText: 'HIDDEN_MOVIE_DIRECTOR',
      page: () => MovieDetailPage(movie: movie()),
    ),
    (
      mediaType: DetailPageMediaType.book,
      title: 'Render Book',
      hiddenText: 'HIDDEN_BOOK_AUTHOR',
      page: () => BookDetailPage(book: book()),
    ),
    (
      mediaType: DetailPageMediaType.game,
      title: 'Render Game',
      hiddenText: 'HIDDEN_GAME_DEVELOPER',
      page: () => GameDetailPage(game: game()),
    ),
  ];

  for (final testCase in hiddenHeaderCases) {
    testWidgets('${testCase.mediaType} hides the configured header module',
        (tester) async {
      await seedSummaryOnlyDesign(
        tester,
        testCase.mediaType,
        headerVisible: false,
      );
      await pumpPage(tester, testCase.page());
      await pumpUntilGone(tester, find.text(testCase.hiddenText));

      expect(find.text(testCase.title), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final headerStyle in [
    DetailPageModuleStyle.immersive,
    DetailPageModuleStyle.magazine,
  ]) {
    testWidgets('movie renders $headerStyle header without layout errors',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await seedSummaryOnlyDesign(
        tester,
        DetailPageMediaType.movie,
        headerStyle: headerStyle,
      );
      final detailedMovie = movie().copyWith(
        title: 'A very long movie title that wraps across several lines',
        releaseDate: DateTime(2026, 12, 10),
        directors: const ['A director with a long name'],
        genres: const ['Science Fiction', 'Adventure'],
        rating: 9.4,
        duration: 169,
      );
      await pumpPage(tester, MovieDetailPage(movie: detailedMovie));
      final header = find.byKey(ValueKey('movie-header-$headerStyle'));
      await pumpUntilFound(tester, header);

      expect(header, findsOneWidget);
      expect(
        find.descendant(
          of: header,
          matching: find.text(
            'A very long movie title that wraps across several lines',
          ),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  final legacyStyleCases = <({
    String mediaType,
    String hiddenText,
    Widget Function() page,
  })>[
    (
      mediaType: DetailPageMediaType.movie,
      hiddenText: 'HIDDEN_MOVIE_DIRECTOR',
      page: () => MovieDetailPage(movie: movie()),
    ),
    (
      mediaType: DetailPageMediaType.book,
      hiddenText: 'HIDDEN_BOOK_AUTHOR',
      page: () => BookDetailPage(book: book()),
    ),
    (
      mediaType: DetailPageMediaType.game,
      hiddenText: 'HIDDEN_GAME_DEVELOPER',
      page: () => GameDetailPage(game: game()),
    ),
  ];

  testWidgets('custom design option is disabled until a design is active',
      (tester) async {
    await pumpPage(tester, MovieDetailPage(movie: movie()));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('切换样式').first);
    await pumpUntilFound(tester, find.text('详情页样式'));

    final customTile = find.ancestor(
      of: find.text('自定义方案'),
      matching: find.byType(ListTile),
    );
    expect(customTile, findsOneWidget);
    expect(tester.widget<ListTile>(customTile).enabled, isFalse);
    expect(find.text('未使用自定义方案'), findsOneWidget);
    expect(find.text('设置自定义方案'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tapAt(const Offset(10, 10));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  });

  for (final testCase in legacyStyleCases) {
    testWidgets(
        '${testCase.mediaType} can switch from a custom design to a legacy style',
        (tester) async {
      await seedSummaryOnlyDesign(tester, testCase.mediaType);
      await pumpPage(tester, testCase.page());
      await pumpUntilGone(tester, find.text(testCase.hiddenText));

      await tester.tap(find.byTooltip('切换样式').first);
      await pumpUntilFound(tester, find.text('详情页样式'));

      expect(find.text('默认样式'), findsOneWidget);
      expect(find.text('毛玻璃层叠'), findsOneWidget);
      expect(find.text('浅色极简'), findsOneWidget);
      expect(find.text('豆瓣风格'), findsOneWidget);
      expect(find.text('自定义方案'), findsOneWidget);
      expect(find.text('设置自定义方案'), findsOneWidget);
      final customTile = find.ancestor(
        of: find.text('自定义方案'),
        matching: find.byType(ListTile),
      );
      expect(tester.widget<ListTile>(customTile).enabled, isTrue);

      await tester.tap(find.text('豆瓣风格'));
      await pumpUntilGone(tester, find.text('详情页样式'));

      final active = await tester.runAsync(
        () => dao.getActiveDesign(testCase.mediaType),
      );
      expect(active, isNull);
      expect(UserPrefs().detailPageStyleForType(testCase.mediaType), 3);
      expect(
        await tester.runAsync(
          () => dao.getDesignsForType(testCase.mediaType),
        ),
        hasLength(1),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
