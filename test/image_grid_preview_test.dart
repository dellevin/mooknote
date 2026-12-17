import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/widgets/fade_in_local_image.dart';
import 'package:mooknote/widgets/image_grid_editor.dart';

void main() {
  late Directory tempDir;
  late List<String> images;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('mooknote-preview-test');
    // 1×1 PNG，仅用于让图片组件走真实文件加载路径。
    final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=');
    images = [
      for (var i = 0; i < 2; i++)
        (await File('${tempDir.path}/image-$i.png').writeAsBytes(bytes)).path,
    ];
  });

  // Windows 下图片句柄可能延迟释放，临时文件留给系统清理。

  testWidgets('progress image preview is full-screen and supports paging',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ImageGridEditor(images: images)),
    ));
    await tester.pumpAndSettle();
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FadeInLocalImage).first);
    await tester.pumpAndSettle();
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    final viewer = tester.getRect(find.byType(InteractiveViewer));
    expect(viewer.size, const Size(390, 844));
    expect(find.text('1 / 2'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(PageView), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
