import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/people/person_detail_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final now = DateTime.utc(2026, 12, 17);
final date = DateTime.utc(2020, 1, 1);

Movie movie(String id, String title, {DateTime? release, DateTime? created}) =>
    Movie(
      id: id,
      title: title,
      status: 'watched',
      releaseDate: release,
      createdAt: created ?? now,
      updatedAt: now,
    );

Book book(String id, String title, DateTime published) => Book(
      id: id,
      title: title,
      status: 'read',
      publishDate: published,
      createdAt: now,
      updatedAt: now,
    );

Game game(String id, String title, DateTime released) => Game(
      id: id,
      title: title,
      status: 'played',
      releaseDate: released,
      createdAt: now,
      updatedAt: now,
    );

class _PersonProvider extends AppProvider {
  @override
  List<Movie> get movies => [
        movie('m-later', '后来',
            release: DateTime.utc(2020), created: DateTime.utc(2023)),
        movie('m-afei', '阿飞正传',
            release: DateTime.utc(2022), created: DateTime.utc(2021)),
        movie('m-zulu', 'Zulu', created: DateTime.utc(2024)),
      ];

  @override
  List<Book> get books => [
        book('b-old', '旧书', DateTime.utc(2010)),
        book('b-new', '新书', DateTime.utc(2020)),
      ];

  @override
  List<Game> get games => [
        game('g-old', '旧游戏', DateTime.utc(2011)),
        game('g-new', '新游戏', DateTime.utc(2021)),
      ];

  @override
  Future<List<MoviePerson>> getPersonMovies(String personId) async => [
        for (final id in ['m-later', 'm-afei', 'm-zulu'])
          MoviePerson(
              id: 'mp-$id', movieId: id, personId: personId, roleType: 'actor'),
      ];

  @override
  Future<List<BookPerson>> getPersonBooks(String personId) async => [
        for (final id in ['b-old', 'b-new'])
          BookPerson(
              id: 'bp-$id', bookId: id, personId: personId, roleType: 'author'),
      ];

  @override
  Future<List<GamePerson>> getPersonGames(String personId) async => [
        for (final id in ['g-old', 'g-new'])
          GamePerson(
              id: 'gp-$id',
              gameId: id,
              personId: personId,
              roleType: 'developer'),
      ];

  @override
  Future<PersonWorks<Movie, MoviePerson>> loadPersonMovieWorks(
          String personId) async =>
      PersonWorks(works: movies, relations: await getPersonMovies(personId));

  @override
  Future<PersonWorks<Book, BookPerson>> loadPersonBookWorks(
          String personId) async =>
      PersonWorks(works: books, relations: await getPersonBooks(personId));

  @override
  Future<PersonWorks<Game, GamePerson>> loadPersonGameWorks(
          String personId) async =>
      PersonWorks(works: games, relations: await getPersonGames(personId));
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  Future<void> openPage(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
      value: _PersonProvider(),
      child: MaterialApp(
        home: PersonDetailPage(
          person: Person(
            id: 'person',
            name: '测试人物',
            createdAt: now,
            updatedAt: now,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  List<String> visibleOrder(WidgetTester tester, List<String> titles) {
    final result = [...titles];
    result.sort((a, b) => tester
        .getTopLeft(find.text(a))
        .dy
        .compareTo(tester.getTopLeft(find.text(b)).dy));
    return result;
  }

  Future<void> selectSort(
      WidgetTester tester, String current, String option) async {
    await tester.tap(find.text(current));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option));
    await tester.pumpAndSettle();
  }

  testWidgets('sorts each media group and remembers selection', (tester) async {
    await openPage(tester);
    final movieTitles = ['后来', '阿飞正传', 'Zulu'];
    expect(visibleOrder(tester, movieTitles), movieTitles);

    await selectSort(tester, '默认排序', '上映/出版/发售时间');
    expect(visibleOrder(tester, movieTitles), ['阿飞正传', '后来', 'Zulu']);
    expect(visibleOrder(tester, ['旧书', '新书']), ['新书', '旧书']);
    expect(visibleOrder(tester, ['旧游戏', '新游戏']), ['新游戏', '旧游戏']);
    expect(UserPrefs().personWorksSortMode, 'releaseDate');

    await selectSort(tester, '上映/出版/发售时间', '创建时间');
    expect(visibleOrder(tester, movieTitles), ['Zulu', '后来', '阿飞正传']);
    expect(UserPrefs().personWorksSortMode, 'createdAt');

    await selectSort(tester, '创建时间', '作品名称');
    expect(visibleOrder(tester, movieTitles), ['阿飞正传', '后来', 'Zulu']);
    expect(UserPrefs().personWorksSortMode, 'title');
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await openPage(tester);
    expect(find.text('作品名称'), findsOneWidget);
    expect(visibleOrder(tester, movieTitles), ['阿飞正传', '后来', 'Zulu']);
  });
}
