import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/widgets/frosted_background.dart';
import 'package:mooknote/utils/slide_up_page_route.dart';
import 'package:mooknote/utils/theme/app_theme.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CoverProvider extends AppProvider {
  final String path;
  _CoverProvider(this.path);
  @override
  String? get frostedCoverPath => path;
}

void main() {
  for (final materialRoute in [false, true]) {
    testWidgets(
        'page background stays opaque on push and pop: material=$materialRoute',
        (tester) async {
      SharedPreferences.setMockInitialValues({'themeMode': 3});
      await UserPrefs.init();
      final dir = await tester.runAsync(
          () => Directory.systemTemp.createTemp('mooknote-route-cover-'));
      final cover = await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawColor(const Color(0xFF80A060), BlendMode.src);
        final picture = recorder.endRecording();
        final image = await picture.toImage(4, 4);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = await File('${dir!.path}/cover.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
        picture.dispose();
        return file;
      });
      addTearDown(() => dir!.delete(recursive: true));
      late BuildContext preloadContext;
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
        preloadContext = context;
        return const SizedBox.shrink();
      })));
      await tester.runAsync(() => precacheImage(
            FrostedBackground.imageProvider(preloadContext, cover!.path),
            preloadContext,
          ).timeout(const Duration(seconds: 5)));
      final provider = _CoverProvider(cover!.path);
      await provider.loadThemeMode();
      final boundaryKey = GlobalKey();
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            navigatorKey: navigatorKey,
            theme: AppTheme.frostedTheme,
            home: const Scaffold(backgroundColor: Color(0xFFFF0000)),
          ),
        ),
      ));
      Future<int> backgroundRed() async {
        final boundary = boundaryKey.currentContext!.findRenderObject()
            as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes =
            await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        final red = bytes!.getUint8((150 * image.width + 100) * 4);
        image.dispose();
        return red;
      }

      expect(await tester.runAsync(backgroundRed), 255);
      const page = Scaffold(body: Center(child: Text('详情')));
      navigatorKey.currentState!.push(materialRoute
          ? MaterialPageRoute<void>(builder: (_) => page)
          : SlideUpPageRoute(page: page));
      await tester.pump();
      for (final step in [25, 55, 100]) {
        await tester.pump(Duration(milliseconds: step));
        // 上一页是纯红色；已解码封面为绿色，遮罩后红通道约为 70。
        expect(await tester.runAsync(backgroundRed), inInclusiveRange(60, 80));
      }
      await tester.pumpAndSettle();
      expect(await tester.runAsync(backgroundRed), inInclusiveRange(60, 80));
      navigatorKey.currentState!.pop();
      await tester.pump();
      for (final step in [25, 55, 100]) {
        await tester.pump(Duration(milliseconds: step));
        expect(await tester.runAsync(backgroundRed), inInclusiveRange(60, 80));
      }
      await tester.pumpAndSettle();
      expect(await tester.runAsync(backgroundRed), 255);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();
    });
  }
}
