import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/person_name_link.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePersonProvider extends AppProvider {
  final List<Person> results;

  _FakePersonProvider(this.results);

  @override
  List<Person> get people => results;

  @override
  Future<void> ensurePeopleLoaded() async {}

  @override
  Future<List<Person>> searchPeople(String keyword) async => results;

  @override
  Future<PersonWorks<Movie, MoviePerson>> loadPersonMovieWorks(
          String personId) async =>
      const PersonWorks<Movie, MoviePerson>(
          works: <Movie>[], relations: <MoviePerson>[]);

  @override
  Future<PersonWorks<Book, BookPerson>> loadPersonBookWorks(
          String personId) async =>
      const PersonWorks<Book, BookPerson>(
          works: <Book>[], relations: <BookPerson>[]);

  @override
  Future<PersonWorks<Game, GamePerson>> loadPersonGameWorks(
          String personId) async =>
      const PersonWorks<Game, GamePerson>(
          works: <Game>[], relations: <GamePerson>[]);
}

Person _person(String id, String name, {List<String> aliases = const []}) {
  final now = DateTime.utc(2026, 12, 23);
  return Person(
    id: id,
    name: name,
    alternateNames: aliases,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  test('person metadata labels and name splitting are explicit', () {
    expect(isPersonMetadataLabel('导演'), isTrue);
    expect(isPersonMetadataLabel('作者'), isTrue);
    expect(isPersonMetadataLabel('开发者'), isTrue);
    expect(isPersonMetadataLabel('出版社'), isFalse);
    expect(isPersonMetadataLabel('平台'), isFalse);
    expect(splitPersonNames('张三，李四、王五'), ['张三', '李四', '王五']);
  });

  Future<void> openLookup(WidgetTester tester, List<Person> people) async {
    final provider = _FakePersonProvider(people);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => PersonNameLookup.open(context, '张三'),
                child: const Text('lookup'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('lookup'));
    await tester.pumpAndSettle();
  }

  testWidgets('one match opens person sheet directly', (tester) async {
    await openLookup(tester, [_person('p1', '张三', aliases: ['唯一别名'])]);

    expect(find.text('选择人物'), findsNothing);
    expect(find.text('唯一别名'), findsOneWidget);
  });

  testWidgets('tapping a rendered name starts lookup', (tester) async {
    final provider = _FakePersonProvider([_person('p1', '张三')]);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(
            body: PersonNamesText(names: ['张三']),
          ),
        ),
      ),
    );

    await tester.tap(find.text('张三'));
    await tester.pumpAndSettle();

    expect(find.text('选择人物'), findsNothing);
    expect(find.text('详情'), findsOneWidget);
  });

  testWidgets('multiple matches require selection before opening sheet',
      (tester) async {
    await openLookup(tester, [
      _person('p1', '张三'),
      _person('p2', '张三', aliases: ['第二个人的别名']),
    ]);

    expect(find.text('选择人物'), findsOneWidget);
    expect(find.byType(ListTile), findsNWidgets(2));

    await tester.tap(find.byType(ListTile).at(1));
    await tester.pumpAndSettle();

    expect(find.text('选择人物'), findsNothing);
    expect(find.text('第二个人的别名'), findsOneWidget);
  });
}
