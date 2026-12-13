import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/note/note_share_page.dart';
import 'package:mooknote/services/movie_share_service.dart';
import 'package:mooknote/widgets/fade_in_local_image.dart';

void main() {
  testWidgets('note share poster is text-first and strips markdown',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final service = MovieShareService(
      client: MockClient((_) async => http.Response('', 500)),
    );
    addTearDown(service.dispose);
    final now = DateTime(2026, 12, 13, 14, 30);
    final note = Note(
      id: 'note-id',
      title: '冬日下午的片段',
      content: '**正文优先**，图片只是附件。',
      tags: const ['生活', '随笔'],
      createdAt: now,
      updatedAt: now,
    );

    await tester.pumpWidget(MaterialApp(
      home: NoteSharePage(note: note, shareService: service),
    ));
    await tester.pump();

    expect(find.text('MOOKNOTE · NOTE'), findsOneWidget);
    expect(find.text('冬日下午的片段'), findsOneWidget);
    expect(find.text('#生活'), findsOneWidget);
    expect(find.text('#随笔'), findsOneWidget);
    expect(find.text('正文优先，图片只是附件。'), findsOneWidget);
    expect(find.text('**正文优先**，图片只是附件。'), findsNothing);
    expect(find.byType(FadeInLocalImage), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
