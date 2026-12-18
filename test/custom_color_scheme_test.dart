import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/l10n/app_strings.dart';
import 'package:mooknote/pages/profile/appearance_settings_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/theme/app_theme.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const primary = Color(0xFFD04638);
  const secondary = Color(0xFF278F70);

  setUp(() async {
    SharedPreferences.setMockInitialValues({'languageMode': 1});
    await UserPrefs.init();
  });

  test(
      'custom colors persist, restore, and survive switching to built-in colors',
      () async {
    final provider = AppProvider();
    await provider.loadThemeMode();
    expect(await provider.applyCustomColorScheme(primary, secondary), isTrue);
    expect(provider.colorSchemeIndex, AppTheme.customColorSchemeIndex);
    final restored = AppProvider();
    await restored.loadThemeMode();
    expect(restored.colorSchemeIndex, AppTheme.customColorSchemeIndex);
    expect(restored.customPrimaryColor, primary);
    expect(restored.customSecondaryColor, secondary);
    restored.setColorScheme(2);
    await restored.reloadPreferencesFromStorage();
    expect(restored.colorSchemeIndex, 2);
    expect(restored.customPrimaryColor, primary);
    restored.setColorScheme(AppTheme.customColorSchemeIndex);
    await restored.reloadPreferencesFromStorage();
    expect(restored.colorSchemeIndex, AppTheme.customColorSchemeIndex);
    expect(restored.customSecondaryColor, secondary);
    provider.dispose();
    restored.dispose();
  });

  test('custom colors work independently and do not modify built-in themes',
      () {
    final light = AppTheme.getLightTheme(AppTheme.customColorSchemeIndex,
        customPrimary: primary, customSecondary: secondary);
    final changed = AppTheme.getLightTheme(AppTheme.customColorSchemeIndex,
        customPrimary: primary, customSecondary: Colors.blue);
    expect(light.colorScheme.primary, changed.colorScheme.primary);
    expect(light.colorScheme.secondary, isNot(changed.colorScheme.secondary));
    expect(AppTheme.getLightTheme(0, customPrimary: primary).colorScheme,
        AppTheme.lightTheme.colorScheme);
    expect(AppTheme.getDarkTheme(2, customPrimary: primary).colorScheme,
        AppTheme.getDarkTheme(2).colorScheme);
  });

  test('generated colors preserve readable contrast, including extreme seeds',
      () {
    double contrast(Color a, Color b) {
      final l1 = a.computeLuminance();
      final l2 = b.computeLuminance();
      return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
    }

    for (final brightness in Brightness.values) {
      for (final seed in [primary, Colors.white, Colors.black, Colors.yellow]) {
        final scheme = AppTheme.customScheme(brightness, seed, secondary);
        expect(contrast(scheme.primary, scheme.onPrimary),
            greaterThanOrEqualTo(4.5));
        expect(contrast(scheme.secondary, scheme.onSecondary),
            greaterThanOrEqualTo(4.5));
        expect(contrast(scheme.surface, scheme.onSurface),
            greaterThanOrEqualTo(4.5));
      }
    }
    final glass = AppTheme.getFrostedTheme(
        customPrimary: primary, customSecondary: secondary);
    expect(glass.scaffoldBackgroundColor, Colors.transparent);
    expect(
        glass.colorScheme.surface, AppTheme.frostedTheme.colorScheme.surface);
    expect(glass.colorScheme.primary,
        AppTheme.customScheme(Brightness.dark, primary, secondary).primary);
    expect(glass.colorScheme.secondary,
        AppTheme.customScheme(Brightness.dark, primary, secondary).secondary);
  });

  Future<void> pumpSettings(WidgetTester tester, AppProvider provider,
      {double textScale = 1}) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
      value: provider,
      child: Consumer<AppProvider>(
          builder: (context, value, _) => MaterialApp(
                theme: value.frostedActive
                    ? AppTheme.getFrostedTheme(
                        customPrimary: value.colorSchemeIndex ==
                                AppTheme.customColorSchemeIndex
                            ? value.customPrimaryColor
                            : null,
                        customSecondary: value.customSecondaryColor,
                      )
                    : AppTheme.getLightTheme(value.colorSchemeIndex,
                        customPrimary: value.customPrimaryColor,
                        customSecondary: value.customSecondaryColor),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(textScale)),
                  child: child!,
                ),
                home: const AppearanceSettingsPage(),
              )),
    ));
  }

  Future<void> openEditor(WidgetTester tester) async {
    final tile = find.byKey(const ValueKey('custom-color-scheme'));
    await tester.scrollUntilVisible(tile, 200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(tile);
    await tester.pumpAndSettle();
  }

  Future<void> chooseHex(WidgetTester tester, bool primary, String hex) async {
    final row =
        find.byKey(ValueKey(primary ? 'custom-primary' : 'custom-secondary'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('custom-color-hex'));
    await tester.ensureVisible(field);
    await tester.enterText(field, hex);
    await tester.tap(find.widgetWithText(FilledButton, '确定'));
    await tester.pumpAndSettle();
  }

  testWidgets('custom colors is the final grid card with the same dimensions',
      (tester) async {
    final provider = AppProvider();
    await provider.loadThemeMode();
    await pumpSettings(tester, provider);
    final custom = find.byKey(const ValueKey('custom-color-scheme'));
    await tester.scrollUntilVisible(custom, 200,
        scrollable: find.byType(Scrollable).first);
    final previous = find
        .ancestor(of: find.text('米黄'), matching: find.byType(GestureDetector))
        .first;
    expect(tester.getSize(custom), tester.getSize(previous));
    expect(tester.getTopLeft(custom).dy, tester.getTopLeft(previous).dy);
    expect(tester.getTopLeft(custom).dx,
        greaterThan(tester.getTopLeft(previous).dx));
    expect(
        tester
            .widget<GridView>(find.byType(GridView))
            .childrenDelegate
            .estimatedChildCount,
        AppTheme.seedColors.length + 2);
    expect(find.text('主色与辅助色'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
  });

  for (final frosted in [false, true]) {
    testWidgets('custom color draft previews and applies: frosted=$frosted',
        (tester) async {
      if (frosted) await UserPrefs().setThemeMode(3);
      final provider = AppProvider();
      await provider.loadThemeMode();
      await pumpSettings(tester, provider);
      await openEditor(tester);
      expect(
          find.byKey(const ValueKey('custom-preview-light')), findsOneWidget);
      expect(find.byKey(const ValueKey('custom-preview-dark')), findsOneWidget);
      await chooseHex(tester, true, 'D04638');
      await chooseHex(tester, false, '278F70');
      expect(find.text('#D04638'), findsOneWidget);
      expect(find.text('#278F70'), findsOneWidget);
      expect(provider.colorSchemeIndex, 0);
      final expected =
          AppTheme.customScheme(Brightness.light, primary, secondary);
      final previewColors = tester
          .widgetList<DecoratedBox>(find.descendant(
            of: find.byKey(const ValueKey('custom-preview-light')),
            matching: find.byType(DecoratedBox),
          ))
          .map((box) => (box.decoration as BoxDecoration).color);
      expect(
          previewColors, containsAll([expected.primary, expected.secondary]));
      await tester.ensureVisible(find.text('保存并应用'));
      await tester.tap(find.text('保存并应用'));
      await tester.pumpAndSettle();
      expect(find.text('保存并应用'), findsNothing);
      expect(provider.colorSchemeIndex, AppTheme.customColorSchemeIndex);
      expect(provider.customPrimaryColor, primary);
      expect(provider.customSecondaryColor, secondary);
      expect(provider.frostedActive, frosted);
      final theme =
          Theme.of(tester.element(find.byType(AppearanceSettingsPage)));
      expect(
          theme.colorScheme.primary,
          AppTheme.customScheme(frosted ? Brightness.dark : Brightness.light,
                  primary, secondary)
              .primary);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();
    });
  }

  testWidgets('closing the editor discards draft colors', (tester) async {
    final provider = AppProvider();
    await provider.loadThemeMode();
    final old = provider.customPrimaryColor;
    await pumpSettings(tester, provider);
    await openEditor(tester);
    await chooseHex(tester, true, 'D04638');
    await tester.ensureVisible(find.byTooltip('关闭'));
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(provider.customPrimaryColor, old);
    expect(provider.colorSchemeIndex, 0);
    expect(UserPrefs().customSchemeColors.primary, old.toARGB32());
    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
  });

  testWidgets('picker rejects incomplete hex and supports RGB sliders',
      (tester) async {
    final provider = AppProvider();
    await provider.loadThemeMode();
    await pumpSettings(tester, provider);
    await openEditor(tester);
    await tester.tap(find.byKey(const ValueKey('custom-primary')));
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('custom-color-hex'));
    await tester.enterText(field, '12');
    await tester.pump();
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '确定'))
            .onPressed,
        isNull);
    final slider = tester
        .widget<Slider>(find.byKey(const ValueKey('custom-color-channel-0')));
    slider.onChanged!(200);
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, startsWith('C8'));
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '确定'))
            .onPressed,
        isNotNull);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('#3F51B5'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
  });

  testWidgets('English and large text fit the narrow editor', (tester) async {
    await UserPrefs().setLanguageMode(2);
    final provider = AppProvider();
    await provider.loadThemeMode();
    addTearDown(() {
      AppStrings.isEnglish = false;
      AppStrings.followSystem = true;
    });
    await pumpSettings(tester, provider, textScale: 1.5);
    await openEditor(tester);
    expect(find.text('Custom colors'), findsWidgets);
    final primaryRow = find.byKey(const ValueKey('custom-primary'));
    await tester.ensureVisible(primaryRow);
    await tester.tap(primaryRow);
    await tester.pumpAndSettle();
    expect(find.text('Choose a color'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
  });
}
