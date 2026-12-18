import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/note/note_share_page.dart';
import 'package:mooknote/services/movie_share_service.dart';
import 'package:mooknote/widgets/fade_in_local_image.dart';

class _NoteShareService extends MovieShareService {
  _NoteShareService()
      : super(client: MockClient((_) async => http.Response('', 500)));
  @override
  Future<MovieShareResult> createNoteShare(Note note) async => MovieShareResult(
      shareId: 'note',
      url: 'https://example.com/note',
      createdAt: DateTime(2026, 12, 18));
}

void main() {
  for (final title in ['', '   ', '笔记标题']) {
    testWidgets('note link caption does not invent a title: "$title"',
        (tester) async {
      final service = _NoteShareService();
      addTearDown(service.dispose);
      final calls = <MethodCall>[];
      const channel = MethodChannel('dev.fluttercommunity.plus/share');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return 'success';
      });
      addTearDown(() => TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null));
      final now = DateTime(2026, 12, 18);
      await tester.pumpWidget(ChangeNotifierProvider(
        create: (_) => AppProvider(),
        child: MaterialApp(
            home: NoteSharePage(
          note: Note(
              id: 'note',
              title: title,
              content: '正文',
              createdAt: now,
              updatedAt: now),
          shareService: service,
        )),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('分享'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('链接分享'));
      await tester.pumpAndSettle();
      expect(calls, hasLength(1));
      final caption = title.trim().isEmpty ? '分享笔记' : '分享笔记：笔记标题';
      expect((calls.single.arguments as Map)['subject'], caption);
      expect(
          ((calls.single.arguments as Map)['text'] as String)
              .split(String.fromCharCode(10)),
          [caption, 'https://example.com/note']);
      expect(tester.takeException(), isNull);
    });
  }

  for (final title in ['', '   ']) {
    testWidgets(
        'untitled note hides title instead of showing a placeholder: "$title"',
        (tester) async {
      final service = MovieShareService(
          client: MockClient((_) async => http.Response('', 500)));
      addTearDown(service.dispose);
      final now = DateTime(2026, 12, 18);
      await tester.pumpWidget(MaterialApp(
          home: NoteSharePage(
        note: Note(
            id: 'no-title',
            title: title,
            content: '只有正文',
            createdAt: now,
            updatedAt: now),
        shareService: service,
      )));
      await tester.pump();
      expect(find.text('无标题'), findsNothing);
      expect(find.text('只有正文'), findsOneWidget);
      expect(
          find.byWidgetPredicate(
              (widget) => widget is Text && widget.style?.fontSize == 26),
          findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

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

  for (final count in [1, 4, 5]) {
    testWidgets(
        'poster shows image previews without a numeric image label: $count',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final service = _NoteShareService();
      addTearDown(service.dispose);
      final now = DateTime(2026, 12, 18);
      final note = Note(
        id: 'images-$count',
        title: '带图笔记',
        content: '分享正文',
        images: List.generate(count, (index) => 'missing-$index.png'),
        createdAt: now,
        updatedAt: now,
      );
      await tester.pumpWidget(MaterialApp(
        home: NoteSharePage(note: note, shareService: service),
      ));
      await tester.pump();

      expect(find.text('$count 图'), findsNothing);
      expect(find.byIcon(Icons.image_outlined), findsNothing);
      expect(
          find.byType(FadeInLocalImage), findsNWidgets(count > 4 ? 3 : count));
      expect(find.text('…'), count > 4 ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
