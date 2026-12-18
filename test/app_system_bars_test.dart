import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/utils/theme/app_theme.dart';
import 'package:mooknote/widgets/app_system_bars.dart';

void main() {
  Future<void> pumpBars(WidgetTester tester, ThemeData theme,
      {double bottomInset = 24}) async {
    await tester.pumpWidget(MaterialApp(
      theme: theme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          padding: EdgeInsets.only(bottom: bottomInset),
        ),
        child: AppSystemBars(child: child!),
      ),
      home: Scaffold(appBar: AppBar(title: const Text('Test'))),
    ));
    await tester.pumpAndSettle();
  }

  SystemUiOverlayStyle style(WidgetTester tester) => tester
      .widget<AnnotatedRegion<SystemUiOverlayStyle>>(find
          .descendant(
              of: find.byType(AppSystemBars),
              matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>))
          .first)
      .value;

  testWidgets('light, dark and seed palettes update navigation color and icons',
      (tester) async {
    for (final theme in [
      AppTheme.lightTheme,
      AppTheme.darkTheme,
      AppTheme.getLightTheme(2),
      AppTheme.getDarkTheme(2),
      AppTheme.getLightTheme(-1, monetColor: Colors.orange),
      AppTheme.frostedTheme,
    ]) {
      await pumpBars(tester, theme);
      final overlay = style(tester);
      expect(overlay.systemNavigationBarColor,
          theme.colorScheme.surface.withValues(alpha: 1));
      expect(
          overlay.systemNavigationBarIconBrightness,
          theme.brightness == Brightness.dark
              ? Brightness.light
              : Brightness.dark);
      expect(overlay.systemNavigationBarContrastEnforced, isFalse);
      expect(overlay.systemNavigationBarDividerColor, Colors.transparent);

      final background = find.descendant(
        of: find.byType(IgnorePointer),
        matching: find.byWidgetPredicate((widget) =>
            widget is ColoredBox &&
            widget.color == overlay.systemNavigationBarColor),
      );
      expect(background, findsOneWidget);
      expect(tester.getSize(background).height, 24);
      // AppBar 的状态栏标注不能把底部导航栏重新覆盖成黑色。
      expect(SystemChrome.latestStyle?.systemNavigationBarColor,
          overlay.systemNavigationBarColor);
      expect(SystemChrome.latestStyle?.systemNavigationBarContrastEnforced,
          isFalse);
    }
  });

  testWidgets('no navigation inset does not paint over content',
      (tester) async {
    await pumpBars(tester, AppTheme.lightTheme, bottomInset: 0);
    expect(
        find.descendant(
            of: find.byType(AppSystemBars), matching: find.byType(Positioned)),
        findsNothing);
  });

  testWidgets('system brightness changes update navigation icons',
      (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      builder: (_, child) => AppSystemBars(child: child!),
      home: const Scaffold(),
    ));
    await tester.pumpAndSettle();
    expect(style(tester).systemNavigationBarIconBrightness, Brightness.dark);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(style(tester).systemNavigationBarIconBrightness, Brightness.light);
    expect(style(tester).systemNavigationBarColor,
        AppTheme.darkTheme.colorScheme.surface);
  });
}
