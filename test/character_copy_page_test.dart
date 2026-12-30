import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/character/character_form_page.dart';
import 'package:mooknote/pages/character/character_copy_page.dart';
import 'package:mooknote/pages/character/character_list_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/utils/theme/app_theme.dart';
import 'package:mooknote/widgets/app_overlay.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mooknote/services/search/search_document.dart';
import 'package:mooknote/services/search/search_ranking.dart';

final _now = DateTime.utc(2026, 12, 30);

class _CopyProvider extends AppProvider {
  final bool frosted;
  _CopyProvider({this.frosted = false});

  @override
  bool get frostedActive => frosted;

  List<SearchDocument> get _documents => [
        for (final work in books)
          SearchDocument.fromData('book', work.toJson()),
        SearchDocument.fromData('bookCharacter', source.toJson()),
      ];

  @override
  Future<List<SearchHit>> searchLibrary(String query,
          {Set<String>? kinds,
          SearchMode mode = SearchMode.fullText,
          Iterable<String> names = const []}) async =>
      MemorySearchIndex(_documents)
          .search(query, kinds: kinds, mode: mode, names: names);

  @override
  Future<List<SearchDocument>> searchDocuments(
          {required Set<String> kinds, Set<String>? keys}) async =>
      _documents
          .where((doc) =>
              kinds.contains(doc.kind) &&
              (keys == null || keys.contains(doc.key)))
          .toList();

  dynamic copied;
  final source = BookCharacter(
    id: 'source-character',
    bookId: 'source-book',
    name: '唐三',
    role: '主角',
    aliases: const ['小三'],
    description: '角色简介',
    createdAt: _now,
    updatedAt: _now,
  );

  @override
  List<Movie> get movies => [];
  @override
  List<Book> get books => [
        Book(
            id: 'source-book',
            title: '斗罗大陆',
            status: 'reading',
            createdAt: _now,
            updatedAt: _now)
      ];
  @override
  List<Game> get games => [];
  @override
  Future<void> ensureMoviesLoaded() async {}
  @override
  Future<void> ensureBooksLoaded() async {}
  @override
  Future<void> ensureGamesLoaded() async {}
  @override
  Future<List<MovieCharacter>> getAllMovieCharacters() async => [];
  @override
  Future<List<BookCharacter>> getAllBookCharacters() async => [source];
  @override
  Future<List<GameCharacter>> getAllGameCharacters() async => [];
  @override
  Future<List<MovieCharacter>> getMovieCharacters(String movieId) async =>
      copied is MovieCharacter ? [copied as MovieCharacter] : [];
  @override
  Future<List<BookCharacter>> getBookCharacters(String bookId) async =>
      copied is BookCharacter ? [copied as BookCharacter] : [];
  @override
  Future<List<GameCharacter>> getGameCharacters(String gameId) async =>
      copied is GameCharacter ? [copied as GameCharacter] : [];
  @override
  Future<void> addMovieCharacter(MovieCharacter character) async =>
      copied = character;
  @override
  Future<void> addBookCharacter(BookCharacter character) async =>
      copied = character;
  @override
  Future<void> addGameCharacter(GameCharacter character) async =>
      copied = character;
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  for (final (name, theme, frosted) in [
    ('light', AppTheme.lightTheme, false),
    ('dark', AppTheme.darkTheme, false),
    ('tinted', AppTheme.getLightTheme(2), false),
    ('frosted', AppTheme.frostedTheme, true),
  ]) {
    for (final scale in [1.0, 2.0]) {
      for (final size in [const Size(320, 640), const Size(640, 320)]) {
        testWidgets('add sheet $name scale=$scale size=$size', (tester) async {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final provider = _CopyProvider(frosted: frosted);
          addTearDown(provider.dispose);
          await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: MaterialApp(
              theme: theme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: BookCharactersPage(
                  book: Book(
                id: 'target',
                title: '斗罗大陆2绝世唐门',
                status: 'reading',
                createdAt: _now,
                updatedAt: _now,
              )),
            ),
          ));
          await tester.pumpAndSettle();
          await tester.tap(find.byType(FloatingActionButton));
          await tester.pumpAndSettle();
          final sheet = find.byType(BottomSheet);
          expect(sheet, findsOneWidget);
          expect(tester.widget<BottomSheet>(sheet).backgroundColor,
              frosted ? Colors.transparent : theme.colorScheme.surface);
          final header = tester.widget<Text>(find.text('添加角色'));
          expect(header.style!.fontSize, 15);
          expect(header.style!.fontWeight, FontWeight.w600);
          expect(find.text('填写角色名称、定位和简介'), findsOneWidget);
          expect(find.text('新建独立角色，图片也会复制'), findsOneWidget);
          expect(find.byIcon(Icons.chevron_right), findsNWidgets(2));
          expect(
              tester.widget<Icon>(find.byIcon(Icons.person_add_outlined)).size,
              16);
          expect(
              tester.widget<Icon>(find.byIcon(Icons.copy_outlined)).size, 16);
          expect(tester.getSize(find.widgetWithText(ListTile, '手动添加')).height,
              greaterThanOrEqualTo(48));
          if (frosted) expect(find.byType(FrostedPanel), findsOneWidget);
          await tester.ensureVisible(find.text('从其他作品复制角色'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.byTooltip('关闭'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('关闭'));
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsNothing);
          expect(provider.copied, isNull);
          expect(tester.takeException(), isNull);
        });
        testWidgets('copy page $name scale=$scale size=$size', (tester) async {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final provider = _CopyProvider(frosted: frosted);
          addTearDown(provider.dispose);
          await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: MaterialApp(
              theme: theme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const CharacterCopyPage(
                  entityType: 'movie',
                  entityId: 'target',
                  workTitle: '斗罗大陆2绝世唐门'),
            ),
          ));
          await tester.pumpAndSettle();
          expect(find.text('复制角色'), findsOneWidget);
          expect(find.text('添加到《斗罗大陆2绝世唐门》'), findsOneWidget);
          expect(
              tester.widget<TextField>(find.byType(TextField)).style!.fontSize,
              13);
          expect(tester.widget<Text>(find.text('斗罗大陆')).style!.fontSize, 13);
          expect(tester.widget<Text>(find.text('唐三')).style!.fontSize, 13);
          expect(
              tester.widget<Icon>(find.byIcon(Icons.copy_outlined)).size, 15);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('斗罗大陆'));
          await tester.pumpAndSettle();
          expect(find.text('唐三'), findsNothing);
          await tester.tap(find.text('斗罗大陆'));
          await tester.pumpAndSettle();
          expect(find.text('唐三'), findsOneWidget);
          await tester.ensureVisible(find.text('唐三'));
          await tester.tap(find.text('唐三'));
          await tester.pumpAndSettle();
          expect(find.text('复制并添加'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.text('取消'));
          await tester.tap(find.text('取消'));
          await tester.pumpAndSettle();
          expect(provider.copied, isNull);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  for (final type in ['movie', 'book', 'game']) {
    testWidgets(
        '$type: manual add remains available and related characters can be copied',
        (tester) async {
      final provider = _CopyProvider();
      addTearDown(provider.dispose);
      final page = switch (type) {
        'movie' => MovieCharactersPage(
            movie: Movie(
                id: 'target',
                title: '斗罗大陆2绝世唐门',
                status: 'watching',
                createdAt: _now,
                updatedAt: _now)),
        'book' => BookCharactersPage(
            book: Book(
                id: 'target',
                title: '斗罗大陆2绝世唐门',
                status: 'reading',
                createdAt: _now,
                updatedAt: _now)),
        _ => GameCharactersPage(
            game: Game(
                id: 'target',
                title: '斗罗大陆2绝世唐门',
                status: 'playing',
                createdAt: _now,
                updatedAt: _now)),
      };
      await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: MaterialApp(home: page),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('从其他作品复制角色'), findsOneWidget);
      await tester.tap(find.text('手动添加'));
      await tester.pumpAndSettle();
      expect(find.byType(CharacterFormPage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('从其他作品复制角色'));
      await tester.pumpAndSettle();
      expect(find.text('斗罗大陆'), findsOneWidget);
      expect(find.text('唐三'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          '斗罗大陆2绝世唐门');
      await tester.enterText(find.byType(TextField), '无关作品');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('唐三'), findsNothing);
      expect(find.text('未找到有角色信息的相关作品，可修改或清空关键词'), findsOneWidget);
      await tester.tap(find.byTooltip('清除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('唐三'));
      await tester.pumpAndSettle();
      expect(find.text('复制并添加'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(provider.copied, isNull);
      await tester.tap(find.text('唐三'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('复制并添加'));
      await tester.pumpAndSettle();
      expect(provider.copied, isNotNull);
      expect(provider.copied.id, isNot(provider.source.id));
      expect(provider.copied.name, '唐三');
      expect(provider.copied.aliases, ['小三']);
      expect(provider.copied.description, '角色简介');
      expect(
          switch (type) {
            'movie' => (provider.copied as MovieCharacter).movieId,
            'book' => (provider.copied as BookCharacter).bookId,
            _ => (provider.copied as GameCharacter).gameId,
          },
          'target');
      expect(provider.source.bookId, 'source-book');
      expect(find.text('唐三'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
