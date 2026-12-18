import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/data/database_helper.dart';
import 'package:mooknote/data/movie/movie_dao.dart';
import 'package:mooknote/data/book/book_dao.dart';
import 'package:mooknote/data/game/game_dao.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/profile/appearance_settings_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/frosted_background.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Paths extends PathProviderPlatform {
  final String path;
  _Paths(this.path);
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late PathProviderPlatform originalPaths;
  final now = DateTime(2026, 12, 18);

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('mooknote-frosted-');
    originalPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Paths(dir.path);
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({'themeMode': 3, 'languageMode': 1});
    await UserPrefs.init();
    final db = await DatabaseHelper.instance.database;
    for (final table in ['movies', 'books', 'games']) {
      await db.delete(table);
    }
  });
  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    PathProviderPlatform.instance = originalPaths;
    await dir.delete(recursive: true);
  });

  Future<void> seed(String type, String path) async {
    switch (type) {
      case 'movie':
        await MovieDao().insertMovie(Movie(
            id: 'movie',
            title: '影视',
            status: '已看',
            posterPath: path,
            createdAt: now,
            updatedAt: now));
      case 'book':
        await BookDao().insertBook(Book(
            id: 'book',
            title: '书籍',
            status: '已读',
            coverPath: path,
            createdAt: now,
            updatedAt: now));
      case 'game':
        await GameDao().insertGame(Game(
            id: 'game',
            title: '游戏',
            status: '已玩',
            coverPath: path,
            createdAt: now,
            updatedAt: now));
    }
  }

  for (final type in ['movie', 'book', 'game']) {
    test('$type cover is selected after all media initialize', () async {
      final cover = await File('${dir.path}/$type.png').writeAsBytes([0]);
      await seed(type, cover.path);
      final provider = AppProvider();
      await provider.loadThemeMode();
      expect(provider.frostedActive, isTrue);
      expect(provider.themeMode, ThemeMode.dark);
      expect(UserPrefs().themeMode, 3);
      expect(provider.frostedCoverPath, isNull);
      await provider.initDatabase();
      expect(provider.frostedCoverPath, cover.path);
      provider.dispose();
    });
  }

  test(
      'theme can restore after database initialization and ignore missing files',
      () async {
    await seed('movie', '${dir.path}/missing.png');
    final cover = await File('${dir.path}/valid.png').writeAsBytes([0]);
    await seed('game', cover.path);
    final provider = AppProvider();
    await provider.initDatabase();
    expect(provider.frostedCoverPath, isNull);
    await provider.loadThemeMode();
    expect(provider.frostedCoverPath, cover.path);
    provider.dispose();
  });

  test('background stays stable during preferences and media reloads',
      () async {
    final cover = await File('${dir.path}/first.png').writeAsBytes([0]);
    await seed('book', cover.path);
    final provider = AppProvider();
    await provider.loadThemeMode();
    await provider.initDatabase();
    await seed('game', 'https://example.com/cover.png');
    await UserPrefs().setColorSchemeIndex(2);
    await provider.reloadPreferencesFromStorage();
    await provider.loadGames();
    await provider.refreshFrostedCover();
    expect(provider.frostedCoverPath, cover.path);
    provider.setThemeMode(ThemeMode.light);
    await provider.reloadPreferencesFromStorage();
    expect(provider.frostedActive, isFalse);
    provider.enableFrosted();
    await provider.reloadPreferencesFromStorage();
    expect(provider.frostedCoverPath, cover.path);
    provider.dispose();

    // A new application session selects from the current pool, not the old path.
    final db = await DatabaseHelper.instance.database;
    await db.delete('books');
    final nextSession = AppProvider();
    await nextSession.loadThemeMode();
    await nextSession.initDatabase();
    expect(nextSession.frostedCoverPath, 'https://example.com/cover.png');
    nextSession.dispose();
  });

  test('empty or missing covers leave the fallback background', () async {
    await seed('movie', '');
    await seed('book', '${dir.path}/absent.png');
    final provider = AppProvider();
    await provider.loadThemeMode();
    await provider.initDatabase();
    expect(provider.frostedActive, isTrue);
    expect(provider.frostedCoverPath, isNull);
    provider.dispose();
  });

  testWidgets('four theme choices persist and do not confuse dark with frosted',
      (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final provider = AppProvider();
    await provider.loadThemeMode();
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: provider,
      child: const MaterialApp(home: AppearanceSettingsPage()),
    ));
    expect(find.text('毛玻璃'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(tester.getTopLeft(find.text('毛玻璃')).dy,
        tester.getTopLeft(find.text('跟随系统')).dy);
    final selector = find.byKey(const ValueKey('theme-mode-selector'));
    expect(tester.widget<SingleChildScrollView>(selector).scrollDirection,
        Axis.horizontal);
    await tester.drag(selector, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('毛玻璃').hitTestable(), findsOneWidget);
    for (final choice in [('浅色模式', 1), ('深色模式', 2), ('跟随系统', 0), ('毛玻璃', 3)]) {
      await tester.ensureVisible(find.text(choice.$1));
      await tester.pumpAndSettle();
      await tester.tap(find.text(choice.$1));
      await tester.pumpAndSettle();
      expect(UserPrefs().themeMode, choice.$2);
      expect(provider.frostedActive, choice.$2 == 3);
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    provider.dispose();
  });

  testWidgets('local cover is rendered behind the blur and dark overlay',
      (tester) async {
    final cover = File('assets/png_notion/movie_empty.png').absolute.path;
    await tester.pumpWidget(MaterialApp(
      home: FrostedBackground(coverPath: cover),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(ImageFiltered), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.cover);
    final resized = image.image as ResizeImage;
    expect((resized.imageProvider as FileImage).file.path, cover);
    expect(resized.width, lessThanOrEqualTo(1080));
    expect(tester.takeException(), isNull);
  });

  testWidgets('preloaded startup cover is visible immediately without a fade',
      (tester) async {
    final file = await tester.runAsync(() =>
        File('assets/png_notion/movie_empty.png')
            .copy('${dir.path}/startup.png'));
    final cover = file!.path;
    late BuildContext imageContext;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      imageContext = context;
      return const SizedBox.shrink();
    })));
    // Start IO in the real async zone before the background widget requests it.
    await tester.runAsync(() => precacheImage(
          FrostedBackground.imageProvider(imageContext, cover),
          imageContext,
        ).timeout(const Duration(seconds: 5)));
    await tester.pumpWidget(MaterialApp(
      home: FrostedBackground(coverPath: cover),
    ));
    final opacity = tester.widget<AnimatedOpacity>(find.descendant(
      of: find.byType(FrostedBackground),
      matching: find.byType(AnimatedOpacity),
    ));
    expect(opacity.opacity, 1);
    expect(opacity.duration, Duration.zero);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('no-cover background uses the existing dark fallback',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: FrostedBackground()));
    expect(find.byType(Image), findsNothing);
    expect(
        tester
            .widget<ColoredBox>(find.descendant(
                of: find.byType(FrostedBackground),
                matching: find.byType(ColoredBox)))
            .color,
        const Color(0xFF121418));
  });
}
