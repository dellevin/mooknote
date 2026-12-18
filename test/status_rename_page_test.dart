import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/pages/profile/status_rename_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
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

  Future<void> pumpPage(
    WidgetTester tester, {
    Size size = const Size(430, 900),
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppProvider(),
        child: const MaterialApp(home: StatusRenamePage()),
      ),
    );
  }

  testWidgets('status editor reveals one compact media module at a time',
      (tester) async {
    await pumpPage(tester);

    expect(find.byKey(const ValueKey('movie-watched')), findsOneWidget);
    expect(find.byKey(const ValueKey('book-read')), findsNothing);
    expect(find.byKey(const ValueKey('game-completed')), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.byKey(const ValueKey('movie-watched-visible')), findsOneWidget);
    expect(find.byKey(const ValueKey('status-rename-save')), findsOneWidget);

    await tester.tap(find.text('阅读').first);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('movie-watched')), findsNothing);
    expect(find.byKey(const ValueKey('book-read')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('restore action is in app bar and guide description fills remaining width',
      (tester) async {
    await pumpPage(tester, size: const Size(320, 640));
    final reset = find.text('恢复默认');
    expect(find.ancestor(of: reset, matching: find.byType(AppBar)), findsOneWidget);
    final description = find.textContaining('点击状态名称进行修改，最多 8 个字');
    final guide = find.ancestor(of: description, matching: find.byType(Container)).first;
    expect(tester.getTopRight(description).dx,
        closeTo(tester.getTopRight(guide).dx - 16, 0.1));
    expect(tester.getTopLeft(description).dx,
        greaterThan(tester.getTopRight(find.byIcon(Icons.tune_rounded)).dx));
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact rows fit a narrow phone viewport', (tester) async {
    await pumpPage(tester, size: const Size(320, 640));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('movie-watched-visible')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a status name opens compact rename sheet',
      (tester) async {
    await pumpPage(tester);

    await tester.tap(find.byKey(const ValueKey('movie-watched-edit')));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), '已经看完电影了');
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    expect(find.text('已经看完电影了'.characters.take(8).toString()), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('visibility switches persist and the final status stays visible',
      (tester) async {
    await pumpPage(tester);

    for (final key in ['watched', 'watching', 'want_to_watch']) {
      await tester.tap(find.byKey(ValueKey('movie-$key-visible')));
      await tester.pump();
    }
    await tester.tap(
      find.byKey(const ValueKey('movie-abandoned-visible')),
    );
    await tester.pump();

    final lastSwitch = tester.widget<Switch>(
      find.byKey(const ValueKey('movie-abandoned-visible')),
    );
    expect(lastSwitch.value, isTrue);
    await tester.pump(const Duration(seconds: 3));

    await tester.tap(find.byKey(const ValueKey('status-rename-save')));
    await tester.pump(const Duration(seconds: 3));

    final saved = Map<String, dynamic>.from(
      jsonDecode(UserPrefs().prefs.getString('statusVisibility_movie')!) as Map,
    );
    expect(saved, {
      'watched': false,
      'watching': false,
      'want_to_watch': false,
      'abandoned': true,
    });
  });

  testWidgets('restore defaults makes every status visible', (tester) async {
    await UserPrefs().setCustomStatusVisibility('movie', {
      'watched': true,
      'watching': false,
      'want_to_watch': false,
      'abandoned': false,
    });
    await pumpPage(tester);

    await tester.tap(find.text('恢复默认'));
    await tester.pump();

    for (final key in ['watched', 'watching', 'want_to_watch', 'abandoned']) {
      final toggle = tester.widget<Switch>(
        find.byKey(ValueKey('movie-$key-visible')),
      );
      expect(toggle.value, isTrue);
    }
  });
}
