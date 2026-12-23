import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/app_overlay.dart';
import 'package:mooknote/widgets/character_info_sheet.dart';
import 'package:mooknote/widgets/frosted_detail_theme.dart';
import 'package:mooknote/widgets/person_info_sheet.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeProvider extends AppProvider {
  @override
  Future<PersonWorks<Movie, MoviePerson>> loadPersonMovieWorks(
          String personId) async =>
      const PersonWorks(works: [], relations: []);

  @override
  Future<PersonWorks<Book, BookPerson>> loadPersonBookWorks(
          String personId) async =>
      const PersonWorks(works: [], relations: []);

  @override
  Future<PersonWorks<Game, GamePerson>> loadPersonGameWorks(
          String personId) async =>
      const PersonWorks(works: [], relations: []);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.utc(2026, 12, 20);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  Future<void> pumpHost(
    WidgetTester tester, {
    required String label,
    required VoidCallback onPressed,
    bool useDetailTheme = true,
  }) async {
    final content = Center(
      child: ElevatedButton(onPressed: onPressed, child: Text(label)),
    );
    await tester.pumpWidget(ChangeNotifierProvider<AppProvider>(
      create: (_) => _FakeProvider(),
      child: MaterialApp(
        home: useDetailTheme
            ? FrostedDetailTheme(imagePath: null, child: content)
            : content,
      ),
    ));
  }

  testWidgets('character sheet uses the detail frosted panel', (tester) async {
    final character = MovieCharacter(
      id: 'character-id',
      movieId: 'movie-id',
      name: 'Alice',
      createdAt: now,
      updatedAt: now,
    );
    await pumpHost(
      tester,
      label: 'open character',
      onPressed: () {},
    );
    final context = tester.element(find.text('open character'));
    CharacterInfoSheet.show(
      context,
      entityType: 'movie',
      entityId: 'movie-id',
      character: character,
    );
    await tester.pumpAndSettle();

    expect(find.byType(FrostedPanel), findsOneWidget);
    final name = tester.widget<Text>(find.text('Alice'));
    expect(name.style?.color, Colors.white);
    final materialColors = tester
        .widgetList<Material>(find.byType(Material))
        .map((material) => material.color)
        .toList();
    expect(materialColors, isNot(contains(Colors.white)),
        reason: 'Material colors: $materialColors');
    expect(tester.takeException(), isNull);
  });

  testWidgets('character sheet accepts explicit frosted from page state',
      (tester) async {
    final character = MovieCharacter(
      id: 'character-id',
      movieId: 'movie-id',
      name: 'Alice',
      createdAt: now,
      updatedAt: now,
    );
    await pumpHost(
      tester,
      label: 'open character',
      onPressed: () {},
      useDetailTheme: false,
    );
    final context = tester.element(find.text('open character'));
    CharacterInfoSheet.show(
      context,
      entityType: 'movie',
      entityId: 'movie-id',
      character: character,
      forceFrosted: true,
    );
    await tester.pumpAndSettle();

    expect(find.byType(FrostedPanel), findsOneWidget);
    final name = tester.widget<Text>(find.text('Alice'));
    expect(name.style?.color, Colors.white);
    expect(tester.takeException(), isNull);
  });

  testWidgets('person sheet uses the same detail frosted panel',
      (tester) async {
    final person = Person(
      id: 'person-id',
      name: 'Bob',
      createdAt: now,
      updatedAt: now,
    );
    await pumpHost(
      tester,
      label: 'open person',
      onPressed: () {},
    );
    final context = tester.element(find.text('open person'));
    PersonInfoSheet.show(context, person);
    await tester.pumpAndSettle();

    expect(find.byType(FrostedPanel), findsOneWidget);
    final name = tester.widget<Text>(find.text('Bob'));
    expect(name.style?.color, Colors.white);
    expect(tester.takeException(), isNull);
  });
}
