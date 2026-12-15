import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/pages/profile/layout_settings_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  testWidgets('home module selector previews each display mode',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppProvider(),
        child: MaterialApp(
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.black),
          ),
          home: const LayoutSettingsPage(),
        ),
      ),
    );

    await tester.tap(find.text('主页模块显示方式'));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('home-module-preview-0-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-leading-preview-stamp')),
        findsOneWidget);

    await tester.tap(find.text('菜单+分类'));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('home-module-preview-0-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-leading-preview-menu')),
        findsOneWidget);

    await tester.tap(find.text('顶部下拉'));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('home-module-preview-1-1')), findsOneWidget);

    await tester.tap(find.text('海报主页'));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('home-module-preview-2-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-leading-preview-menu')),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
