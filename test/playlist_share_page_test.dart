import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/playlist/playlist_share_page.dart';

void main() {
  testWidgets('poster page share button opens playlist share choices',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime(2026, 1, 1);

    await tester.pumpWidget(MaterialApp(
      home: PlaylistSharePage(
        playlist: Playlist(
          id: 'playlist-id',
          name: '测试片单',
          type: 'all',
          createdAt: now,
          updatedAt: now,
        ),
        entries: const [
          PlaylistShareEntry(title: '电影 A'),
          PlaylistShareEntry(title: '书籍 B', type: 'book'),
        ],
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('分享'));
    await tester.pumpAndSettle();

    expect(find.text('分享片单'), findsOneWidget);
    expect(find.text('在线分享（带图）'), findsOneWidget);
    expect(find.text('在线分享（不带图）'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
