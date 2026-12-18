import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/pages/profile/font_picker_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/services/font_download_manager.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FontPaths extends PathProviderPlatform {
  _FontPaths(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final manager = FontDownloadManager();
  late Directory root;
  late PathProviderPlatform originalPaths;

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('mooknote-font-test-');
    originalPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FontPaths(root.path);
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  tearDownAll(() async {
    PathProviderPlatform.instance = originalPaths;
    await root.delete(recursive: true);
  });

  setUp(() async {
    await manager.clearAllCache();
    await UserPrefs().setFontFamily('');
  });

  Future<File> sourceFont() async {
    // Import validates the signature; these tests do not register glyphs.
    return File(path.join(root.path, 'Example.ttf')).writeAsBytes([0, 1, 0, 0]);
  }

  test('import and delete only the cached copy, preserving the source',
      () async {
    final source = await sourceFont();
    final imported = await manager.importFontFile(source.path);
    expect(imported, isNotNull);
    expect((await manager.scanCachedFonts()).length, 1);
    await manager.deleteCachedFont(imported!);
    expect(await manager.scanCachedFonts(), isEmpty);
    expect(await source.exists(), isTrue);
    // A missing cached file is safe to remove again.
    await manager.deleteCachedFont(imported);
  });

  test('reject deleting a file outside the font library', () async {
    final source = await sourceFont();
    await expectLater(
      manager.deleteCachedFont(FontFileInfo(
        path: source.path,
        fileName: 'Example.ttf',
        displayName: 'Example',
      )),
      throwsArgumentError,
    );
    expect(await source.exists(), isTrue);
  });

  Future<void> pumpPage(WidgetTester tester, AppProvider provider) async {
    await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
      value: provider,
      child: const MaterialApp(home: FontPickerPage()),
    ));
    // Let filesystem work finish before waiting for the loading animation.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'empty library offers import and disables redundant reset',
      (tester) => tester.runAsync(() async {
            final provider = AppProvider();
            addTearDown(provider.dispose);
            await pumpPage(tester, provider);
            expect(find.text('尚未导入字体'), findsOneWidget);
            expect(find.text('导入字体'), findsOneWidget);
            expect(
                tester
                    .widget<TextButton>(find.widgetWithText(TextButton, '恢复默认'))
                    .onPressed,
                isNull);
          }));

  testWidgets(
      'pull to refresh rescans both the empty state and a short font list',
      (tester) => tester.runAsync(() async {
            final provider = AppProvider();
            addTearDown(provider.dispose);
            await pumpPage(tester, provider);
            expect(find.text('尚未导入字体'), findsOneWidget);

            final source = await sourceFont();
            final imported = await manager.importFontFile(source.path);
            await tester.drag(find.byType(Scrollable), const Offset(0, 300));
            // Advance the refresh entrance animation and yield for disk I/O.
            for (var i = 0; i < 8; i++) {
              await tester.pump(const Duration(milliseconds: 100));
              await Future<void>.delayed(const Duration(milliseconds: 20));
            }
            await tester.pumpAndSettle();
            expect(find.text('Example.ttf'), findsOneWidget);
            final deleteButton = find.byTooltip('删除字体');
            expect(
                tester.getSize(deleteButton).width, greaterThanOrEqualTo(48));
            expect(
                tester.getSize(deleteButton).height, greaterThanOrEqualTo(48));

            await manager.deleteCachedFont(imported!);
            await tester.drag(find.byType(Scrollable), const Offset(0, 300));
            // Advance the refresh entrance animation and yield for disk I/O.
            for (var i = 0; i < 8; i++) {
              await tester.pump(const Duration(milliseconds: 100));
              await Future<void>.delayed(const Duration(milliseconds: 20));
            }
            await tester.pumpAndSettle();
            expect(find.text('尚未导入字体'), findsOneWidget);
            expect(find.text('Example.ttf'), findsNothing);
          }));

  testWidgets(
      'restore default returns an empty family without clearing imported fonts',
      (tester) => tester.runAsync(() async {
            final source = await sourceFont();
            await manager.importFontFile(source.path);
            await UserPrefs().setFontFamily('Example');
            String? result;
            await tester.pumpWidget(MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () async {
                      result = await Navigator.of(context).push<String>(
                        MaterialPageRoute(
                            builder: (_) => const FontPickerPage()),
                      );
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ));
            await tester.tap(find.text('open'));
            await tester.pump();
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pumpAndSettle();
            await tester.tap(find.text('恢复默认'));
            await tester.pumpAndSettle();
            expect(result, '');
            expect((await manager.scanCachedFonts()).length, 1);
            expect(await source.exists(), isTrue);
          }));

  testWidgets(
      'cancel keeps font; deleting active font restores default',
      (tester) => tester.runAsync(() async {
            final source = await sourceFont();
            await manager.importFontFile(source.path);
            final provider = AppProvider()..setFontFamily('Example');
            addTearDown(provider.dispose);
            await pumpPage(tester, provider);

            await tester.tap(find.byTooltip('删除字体'));
            await tester.pumpAndSettle();
            expect(find.textContaining('后将恢复系统默认字体'), findsOneWidget);
            await tester.tap(find.text('取消'));
            await tester.pumpAndSettle();
            expect(provider.fontFamily, 'Example');
            expect((await manager.scanCachedFonts()).length, 1);

            await tester.tap(find.byTooltip('删除字体'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('删除'));
            await Future<void>.delayed(const Duration(milliseconds: 50));
            await tester.pumpAndSettle();
            expect(provider.fontFamily, isEmpty);
            expect(UserPrefs().fontFamily, isEmpty);
            expect(await manager.scanCachedFonts(), isEmpty);
            expect(await source.exists(), isTrue);
            expect(find.text('尚未导入字体'), findsOneWidget);
          }));
}
