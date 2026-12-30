import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/character/character_detail_page.dart';
import 'package:mooknote/pages/online_search/search_page.dart';
import 'package:mooknote/pages/online_search/search_hub_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/services/search/search_document.dart';
import 'package:mooknote/services/search/search_ranking.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime.utc(2026, 12, 30);
final _source = BookCharacter(
    id: 'source',
    bookId: 'book',
    name: '唐三',
    aliases: const ['小三'],
    createdAt: _now,
    updatedAt: _now);

class _Provider extends AppProvider {
  final documents = <SearchDocument>[
    SearchDocument.fromData(
        'movie',
        Movie(
                id: 'movie',
                title: '影视作品',
                status: 'watching',
                genres: const ['科幻'],
                rating: 7,
                category: 'tv',
                createdAt: _now,
                updatedAt: _now)
            .toJson()),
    SearchDocument.fromData(
        'book',
        Book(
                id: 'book',
                title: '斗罗大陆2绝世唐门',
                status: 'reading',
                category: 'novel',
                rating: 9,
                genres: const ['科幻', '悬疑'],
                createdAt: _now,
                updatedAt: _now)
            .toJson()),
    SearchDocument.fromData(
        'note',
        Note(
                id: 'note',
                title: '笔记作品',
                content: '故人重逢的读后感',
                createdAt: _now,
                updatedAt: _now)
            .toJson()),
    SearchDocument.fromData(
        'episode',
        MovieEpisode(
                id: 'episode',
                movieId: 'movie',
                episodeNo: 17,
                title: '故人重逢',
                createdAt: _now,
                updatedAt: _now)
            .toJson()),
    SearchDocument.fromData('bookCharacter', _source.toJson()),
    SearchDocument.fromData(
        'movieCharacter',
        MovieCharacter(
                id: 'alias',
                movieId: 'movie',
                name: '唐银',
                aliases: const ['唐三'],
                createdAt: _now,
                updatedAt: _now)
            .toJson()),
    SearchDocument.fromData(
        'movieCharacter',
        MovieCharacter(
                id: 'wrong',
                movieId: 'movie',
                name: '唐三藏',
                createdAt: _now,
                updatedAt: _now)
            .toJson()),
  ];
  @override
  Future<MediaDataLease> acquireMediaData(Set<MediaDataDomain> domains) async {
    throw StateError('搜索入口不得预加载全部媒体和人物');
  }

  Completer<void>? gate;
  int searches = 0;
  List<SearchHit> lastHits = [];
  @override
  Future<List<SearchHit>> searchLibrary(String query,
      {Set<String>? kinds,
      SearchMode mode = SearchMode.fullText,
      Iterable<String> names = const []}) async {
    searches++;
    await gate?.future;
    return lastHits = MemorySearchIndex(documents)
        .search(query, kinds: kinds, mode: mode, names: names);
  }

  @override
  Future<List<SearchDocument>> searchDocuments(
          {required Set<String> kinds, Set<String>? keys}) async =>
      documents
          .where((d) =>
              kinds.contains(d.kind) && (keys == null || keys.contains(d.key)))
          .toList();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });
  Future<_Provider> show(WidgetTester tester, Widget page) async {
    final provider = _Provider();
    addTearDown(provider.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
        value: provider, child: MaterialApp(home: page)));
    await tester.pumpAndSettle();
    return provider;
  }

  Future<void> search(WidgetTester tester, String value) async {
    await tester.enterText(find.byType(TextField).first, value);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'global search routes word queries and child matches through shared index',
      (tester) async {
    final provider = await show(tester, const SearchPage());
    await search(tester, '绝世唐门 斗罗大陆');
    expect(find.text('斗罗大陆2绝世唐门'), findsOneWidget);
    expect(provider.searches, greaterThan(0));
    await search(tester, '故人重逢');
    expect(find.text('影视作品'), findsOneWidget);
    expect(find.text('故人重逢的读后感'), findsOneWidget);
  });

  testWidgets(
      'global hash-tag AND search still works across complete documents',
      (tester) async {
    await show(tester, const SearchPage());
    await search(tester, '#科幻#悬疑');
    expect(find.text('斗罗大陆2绝世唐门'), findsOneWidget);
    expect(find.text('影视作品'), findsNothing);
  });

  testWidgets(
      'same-character section queries aliases even without passed appearances',
      (tester) async {
    final provider = await show(
        tester,
        CharacterDetailPage(
            entityType: 'book', entityId: 'book', character: _source));
    expect(provider.searches, 1);
    expect(find.text('同名角色的其他作品'), findsOneWidget);
    expect(provider.lastHits.map((h) => h.document.id), contains('alias'));
    expect(
        provider.lastHits.map((h) => h.document.id), isNot(contains('wrong')));
    expect(find.text('唐三藏'), findsNothing);
    expect(find.text('影视作品'), findsOneWidget);
  });
  testWidgets(
      'global indexed results still respect rating and media-type filters',
      (tester) async {
    await show(tester, const SearchPage());
    await search(tester, '作品');
    expect(find.text('影视作品'), findsOneWidget);
    await tester.ensureVisible(find.text('评分筛选'));
    await tester.tap(find.text('评分筛选'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find
            .descendant(
                of: find.byType(BottomSheet), matching: find.byType(TextField))
            .at(0),
        '8');
    await tester.enterText(
        find
            .descendant(
                of: find.byType(BottomSheet), matching: find.byType(TextField))
            .at(1),
        '10');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('影视作品'), findsNothing);
    await search(tester, '斗罗大陆');
    expect(find.text('斗罗大陆2绝世唐门'), findsOneWidget);
    await tester.ensureVisible(find.text('书籍').first);
    await tester.tap(find.text('书籍').first);
    await tester.pumpAndSettle();
    expect(find.text('斗罗大陆2绝世唐门'), findsNothing);
  });
  testWidgets(
      'real search hub opens local search without a full-library load gate',
      (tester) async {
    await show(tester, const SearchHubPage(initialMode: 0));
    expect(find.byType(TextField), findsOneWidget);
    await search(tester, '斗罗大陆');
    expect(find.text('斗罗大陆2绝世唐门'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'pending queries show loading rather than the enter-keywords prompt',
      (tester) async {
    final provider = await show(tester, const SearchPage());
    provider.gate = Completer<void>();
    await tester.enterText(find.byType(TextField).first, '斗罗大陆');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('输入关键词搜索'), findsNothing);
    provider.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('斗罗大陆2绝世唐门'), findsOneWidget);
  });
}
