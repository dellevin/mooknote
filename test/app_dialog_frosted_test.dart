import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/theme/app_theme.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/app_overlay.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final frosted in [true, false]) {
    testWidgets('dialog dims rather than blacks out the page: frosted=$frosted',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'themeMode': frosted ? 3 : 1,
        'languageMode': 1,
      });
      await UserPrefs.init();
      final provider = AppProvider();
      await provider.loadThemeMode();
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: provider,
        child: RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            theme: frosted ? AppTheme.frostedTheme : AppTheme.lightTheme,
            home: Builder(
                builder: (context) => Scaffold(
                      backgroundColor: const Color(0xFF80A060),
                      body: Center(
                          child: TextButton(
                        onPressed: () => appDialog<void>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('确认删除'),
                            content: const Text('删除后可在回收站恢复'),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('取消'),
                              )
                            ],
                          ),
                        ),
                        child: const Text('删除'),
                      )),
                    )),
          ),
        ),
      ));
      Future<int> redAt(Offset point) async {
        final boundary = boundaryKey.currentContext!.findRenderObject()
            as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes =
            await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        final red = bytes!
            .getUint8((point.dy.toInt() * image.width + point.dx.toInt()) * 4);
        image.dispose();
        return red;
      }

      Future<int> cornerRed() => redAt(const Offset(20, 20));
      final before = await tester.runAsync(cornerRed);
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(find.text('确认删除'), findsOneWidget);
      expect(find.byType(FrostedPanel), findsNothing);
      final after = await tester.runAsync(cornerRed);
      expect(after, lessThan(before!));
      expect(after, greaterThan(before * 0.35));
      final barrier = tester
          .widgetList<ModalBarrier>(find.byType(ModalBarrier))
          .where((barrier) => barrier.color != null)
          .last;
      expect(barrier.color!.a, closeTo(0.54, 0.01));
      if (frosted) {
        final material = find
            .ancestor(of: find.text('确认删除'), matching: find.byType(Material))
            .first;
        final rect = tester.getRect(material);
        final panelRed = await tester
            .runAsync(() => redAt(Offset(rect.left + 12, rect.center.dy)));
        expect(panelRed, lessThan(25));
        final filters = <BackdropFilterLayer>[];
        void collect(Layer layer) {
          if (layer is BackdropFilterLayer) filters.add(layer);
          if (layer is ContainerLayer) {
            Layer? child = layer.firstChild;
            while (child != null) {
              collect(child);
              child = child.nextSibling;
            }
          }
        }

        final boundary = boundaryKey.currentContext!.findRenderObject()
            as RenderRepaintBoundary;
        collect(boundary.debugLayer!);
        expect(filters, hasLength(1));
        final clip = filters.single.parent as ClipPathLayer;
        expect(clip.clipPath!.getBounds().size, rect.size);
      }
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('确认删除'), findsNothing);
      expect(await tester.runAsync(cornerRed), before);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();
    });
  }
}
