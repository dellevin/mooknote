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

  testWidgets('status editor reveals one media module at a time',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppProvider(),
        child: const MaterialApp(home: StatusRenamePage()),
      ),
    );

    expect(find.byKey(const ValueKey('movie-watched')), findsOneWidget);
    expect(find.byKey(const ValueKey('book-read')), findsNothing);
    expect(find.byKey(const ValueKey('game-completed')), findsNothing);
    expect(find.byKey(const ValueKey('status-rename-save')), findsOneWidget);

    await tester.tap(find.text('阅读').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byKey(const ValueKey('movie-watched')), findsNothing);
    expect(find.byKey(const ValueKey('book-read')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
