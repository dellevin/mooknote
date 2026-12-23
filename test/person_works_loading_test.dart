import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/work_people_section.dart';
import 'package:mooknote/widgets/work_selector_page.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _PersonWorksProvider extends AppProvider {
  final now = DateTime.utc(2026, 12, 23);
  bool moviesLoaded = false;
  bool booksLoaded = false;
  bool gamesLoaded = false;

  late final person = Person(
    id: 'person-id',
    name: '测试人物',
    createdAt: now,
    updatedAt: now,
  );
  late final movie = Movie(
    id: 'movie-id',
    title: '关联影视',
    status: 'watched',
    createdAt: now,
    updatedAt: now,
  );
  late final book = Book(
    id: 'book-id',
    title: '关联书籍',
    status: 'read',
    createdAt: now,
    updatedAt: now,
  );
  late final game = Game(
    id: 'game-id',
    title: '关联游戏',
    status: 'played',
    createdAt: now,
    updatedAt: now,
  );

  late final movieRelation = MoviePerson(
    id: 'movie-person-id',
    movieId: movie.id,
    personId: person.id,
    roleType: 'actor',
  );
  late final bookRelation = BookPerson(
    id: 'book-person-id',
    bookId: book.id,
    personId: person.id,
    roleType: 'author',
  );
  late final gameRelation = GamePerson(
    id: 'game-person-id',
    gameId: game.id,
    personId: person.id,
    roleType: 'developer',
  );

  @override
  List<Person> get people => [person];

  // Simulate lazy media lists: none of the related works are in memory
  // until the corresponding ensure method runs.
  @override
  List<Movie> get movies => moviesLoaded ? [movie] : const [];

  @override
  List<Book> get books => booksLoaded ? [book] : const [];

  @override
  List<Game> get games => gamesLoaded ? [game] : const [];

  @override
  Future<void> ensureMoviesLoaded() async {
    moviesLoaded = true;
  }

  @override
  Future<void> ensureBooksLoaded() async {
    booksLoaded = true;
  }

  @override
  Future<void> ensureGamesLoaded() async {
    gamesLoaded = true;
  }

  @override
  Future<List<MoviePerson>> getMoviePeople(String movieId) async =>
      [movieRelation];

  @override
  Future<List<MoviePerson>> getPersonMovies(String personId) async =>
      [movieRelation];

  @override
  Future<List<BookPerson>> getPersonBooks(String personId) async =>
      [bookRelation];

  @override
  Future<List<GamePerson>> getPersonGames(String personId) async =>
      [gameRelation];

  @override
  Future<PersonWorks<Movie, MoviePerson>> loadPersonMovieWorks(
          String personId) async =>
      PersonWorks(works: [movie], relations: [movieRelation]);

  @override
  Future<PersonWorks<Book, BookPerson>> loadPersonBookWorks(
          String personId) async =>
      PersonWorks(works: [book], relations: [bookRelation]);

  @override
  Future<PersonWorks<Game, GamePerson>> loadPersonGameWorks(
          String personId) async =>
      PersonWorks(works: [game], relations: [gameRelation]);
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  testWidgets('person sheet and detail show works outside lazy media lists',
      (tester) async {
    final provider = _PersonWorksProvider();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(
            body: WorkPeopleSection(
              workId: 'movie-id',
              workType: 'movie',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('测试人物'));
    await tester.pumpAndSettle();

    expect(find.text('关联影视'), findsOneWidget);
    expect(find.text('关联书籍'), findsOneWidget);
    expect(find.text('关联游戏'), findsOneWidget);

    await tester.tap(find.text('详情'));
    await tester.pumpAndSettle();

    expect(find.text('关联影视'), findsOneWidget);
    expect(find.text('关联书籍'), findsOneWidget);
    expect(find.text('关联游戏'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('work selector loads all lazy media lists', (tester) async {
    final provider = _PersonWorksProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: MaterialApp(
          home: WorkSelectorPage(
            personId: provider.person.id,
            initialMovies: [provider.movieRelation],
            initialBooks: [provider.bookRelation],
            initialGames: [provider.gameRelation],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(provider.moviesLoaded, isTrue);
    expect(provider.booksLoaded, isTrue);
    expect(provider.gamesLoaded, isTrue);
    expect(find.text('关联影视'), findsOneWidget);

    await tester.tap(find.text('书籍'));
    await tester.pumpAndSettle();
    expect(find.text('关联书籍'), findsOneWidget);

    await tester.tap(find.text('游戏'));
    await tester.pumpAndSettle();
    expect(find.text('关联游戏'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
