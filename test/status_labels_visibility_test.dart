import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/utils/status_labels.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/book_status_bar.dart';
import 'package:mooknote/widgets/game_status_bar.dart';
import 'package:mooknote/widgets/movie_status_bar.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  setUp(() async {
    await UserPrefs().prefs.clear();
  });

  test('old settings show every status', () {
    expect(StatusLabels.visibleKeys('movie'), [
      'watched',
      'watching',
      'want_to_watch',
      'abandoned',
    ]);
  });

  test('visibility follows custom order and excludes hidden statuses',
      () async {
    await UserPrefs().setCustomStatusOrder('movie', [
      'abandoned',
      'watching',
      'watched',
      'want_to_watch',
    ]);
    await UserPrefs().setCustomStatusVisibility('movie', {
      'watched': true,
      'watching': false,
      'want_to_watch': true,
      'abandoned': true,
    });

    expect(StatusLabels.visibleKeys('movie'), [
      'abandoned',
      'watched',
      'want_to_watch',
    ]);
    expect(StatusLabels.orderedKeys('movie'), [
      'abandoned',
      'watching',
      'watched',
      'want_to_watch',
    ]);
  });

  testWidgets('movie, book and game status bars omit hidden statuses',
      (tester) async {
    await UserPrefs().setCustomStatusVisibility('movie', {
      'watched': true,
      'watching': false,
      'want_to_watch': false,
      'abandoned': false,
    });
    await UserPrefs().setCustomStatusVisibility('book', {
      'read': false,
      'reading': true,
      'want_to_read': false,
      'abandoned': false,
    });
    await UserPrefs().setCustomStatusVisibility('game', {
      'completed': false,
      'playing': false,
      'want_to_play': true,
      'abandoned': false,
    });

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppProvider(),
        child: const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                MovieStatusBar(),
                BookStatusBar(),
                GameStatusBar(),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('已看'), findsOneWidget);
    expect(find.text('在读'), findsOneWidget);
    expect(find.text('想玩'), findsOneWidget);
    expect(find.text('在看'), findsNothing);
    expect(find.text('已读'), findsNothing);
    expect(find.text('已通关'), findsNothing);
  });

  test('invalid all-hidden settings retain the first ordered status', () async {
    await UserPrefs().setCustomStatusOrder('game', [
      'playing',
      'completed',
      'want_to_play',
      'abandoned',
    ]);
    await UserPrefs().setCustomStatusVisibility('game', {
      'completed': false,
      'playing': false,
      'want_to_play': false,
      'abandoned': false,
    });

    expect(StatusLabels.visibleKeys('game'), ['playing']);
  });
}
