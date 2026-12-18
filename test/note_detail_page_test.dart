import 'package:mooknote/utils/note_markdown_codec.dart';
import 'dart:io';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:mooknote/widgets/fade_in_local_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/note/note_detail_page.dart';
import 'package:mooknote/pages/note/note_share_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/detail_action_menu.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ReadingProvider extends AppProvider {
  _ReadingProvider(this.alignment);
  final int alignment;
  @override
  int get noteContentAlign => alignment;
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({'languageMode': 1});
    await UserPrefs.init();
  });

  final now = DateTime(2026, 12, 18);
  final note = Note(
      id: 'note',
      title: '笔记标题',
      content: '笔记正文',
      createdAt: now,
      updatedAt: now);

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => AppProvider(),
      child: MaterialApp(
        routes: {'/note-form': (_) => const Scaffold(body: Text('编辑页面'))},
        home: NoteDetailPage(note: note),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'note actions expand from bottom right without moving the trigger',
      (tester) async {
    await pumpPage(tester);
    expect(find.byType(DetailActionMenu), findsOneWidget);
    expect(find.text('编辑').hitTestable(), findsNothing);
    expect(find.text('删除').hitTestable(), findsNothing);
    final trigger = tester.getCenter(find.byIcon(Icons.more_horiz));
    expect(trigger.dx, tester.getSize(find.byType(Scaffold).first).width - 40);
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.byIcon(Icons.add)), trigger);
    expect(find.text('编辑').hitTestable(), findsOneWidget);
    expect(find.text('删除').hitTestable(), findsOneWidget);
    expect(find.text('分享').hitTestable(), findsOneWidget);
    expect(find.text('添加到片单'), findsNothing);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除笔记'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('编辑').hitTestable(), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('note menu keeps the edit route', (tester) async {
    await pumpPage(tester);
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    expect(find.text('编辑页面'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('note menu opens the share poster', (tester) async {
    await pumpPage(tester);
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('分享'));
    await tester.pumpAndSettle();
    expect(find.byType(NoteSharePage), findsOneWidget);
    expect(find.text('MOOKNOTE · NOTE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final brightness in Brightness.values) {
    for (final alignment in [0, 1, 2]) {
      testWidgets(
          'reading layout fits narrow screen: $brightness align=$alignment',
          (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 740));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final provider = _ReadingProvider(alignment);
        addTearDown(provider.dispose);
        final longNote = note.copyWith(
          title: '记录一段值得留下的时光' * 4,
          content: [
            '# 小标题',
            '**加粗文字** 与 *斜体*，一段适合阅读的正文。' * 6,
            '> 留下触动自己的句子。',
            ['- 第一项', '- 第二项'].join(String.fromCharCode(10)),
            ['```dart', 'print(1);', '```'].join(String.fromCharCode(10)),
          ].join(String.fromCharCode(10) * 2),
          tags: ['生活记录', '这个标签的名称特别长用于验证自动换行', '随想'],
        );
        await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: ThemeData(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.6)),
              child: child!,
            ),
            home: NoteDetailPage(note: longNote),
          ),
        ));
        await tester.pumpAndSettle();
        final title = find.byKey(const ValueKey('note-reading-title'));
        expect(find.ancestor(of: title, matching: find.byType(AppBar)),
            findsNothing);
        expect(find.text('2026.12.18 周五'), findsOneWidget);
        await tester.scrollUntilVisible(find.byType(MarkdownBody), 300,
            scrollable: find
                .descendant(
                    of: find.byKey(const ValueKey('note-reading-scroll')),
                    matching: find.byType(Scrollable))
                .first);
        expect(
            tester
                .widget<MarkdownBody>(find.byType(MarkdownBody))
                .styleSheet!
                .p!
                .fontSize,
            14);
        expect(tester.takeException(), isNull);
        await tester.drag(find.byKey(const ValueKey('note-reading-scroll')),
            const Offset(0, -1400));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(DetailActionMenu), findsOneWidget);
      });
    }
  }

  testWidgets('untitled note has no placeholder or empty heading gap',
      (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => AppProvider(),
      child:
          MaterialApp(home: NoteDetailPage(note: note.copyWith(title: '   '))),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('note-reading-title')), findsNothing);
    expect(find.text('无标题'), findsNothing);
    expect(find.byType(MarkdownBody), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide reading column stays centered with limited line length',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpPage(tester);
    final scroll = find.byKey(const ValueKey('note-reading-scroll'));
    expect(tester.getSize(scroll).width, 768);
    expect(tester.getCenter(scroll).dx, 600);
    expect(tester.takeException(), isNull);
  });

  for (final count in [1, 3]) {
    testWidgets(
        '$count attachments use the reading width and retain image preview',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final path = File('assets/png_notion/movie_empty.png').absolute.path;
      await tester.pumpWidget(ChangeNotifierProvider(
        create: (_) => AppProvider(),
        child: MaterialApp(
            home: NoteDetailPage(
                note: note.copyWith(images: List.filled(count, path)))),
      ));
      await tester.pumpAndSettle();
      final image = find.byType(FadeInLocalImage).first;
      expect(tester.getSize(image).width, count == 1 ? 358 : 114);
      if (count == 3) {
        final images = find.byType(FadeInLocalImage);
        expect(tester.getTopLeft(images.at(0)).dy,
            tester.getTopLeft(images.at(2)).dy);
      }
      await tester.tap(image);
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  for (final alignment in [0, 1, 2]) {
    for (final loose in [false, true]) {
      testWidgets(
          'task boxes preserve checked state align=$alignment loose=$loose',
          (tester) async {
        final provider = _ReadingProvider(alignment);
        addTearDown(provider.dispose);
        final content = ['- [ ] 未完成任务', '- [x] 已完成任务', '- 普通列表']
            .join(String.fromCharCode(10) * (loose ? 2 : 1));
        await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: MaterialApp(
              home: NoteDetailPage(note: note.copyWith(content: content))),
        ));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.check_box_outline_blank), findsOneWidget);
        expect(find.byIcon(Icons.check_box), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final numbered in [false, true]) {
    testWidgets(
        'nested and multiline tasks retain checkboxes numbered=$numbered',
        (tester) async {
      final content = [
        '${numbered ? '1.' : '-'} [ ] 第一项',
        '',
        '    任务的补充说明',
        '',
        '    - [x] 子任务',
        '',
        '${numbered ? '2.' : '-'} [X] 第二项',
        '',
        '```text',
        '- [ ] 代码中的文本不是待办框',
        '```',
      ].join(String.fromCharCode(10));
      await tester.pumpWidget(ChangeNotifierProvider(
        create: (_) => AppProvider(),
        child: MaterialApp(
            home: NoteDetailPage(note: note.copyWith(content: content))),
      ));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_box_outline_blank), findsOneWidget);
      expect(find.byIcon(Icons.check_box), findsNWidgets(2));
      expect(find.textContaining('第一项', findRichText: true), findsWidgets);
      expect(find.textContaining('补充说明', findRichText: true), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('rich editor saved tasks render as tasks rather than bullets',
      (tester) async {
    final source = ['- [ ] 待处理', '- [x] 已处理'].join(String.fromCharCode(10));
    final saved = NoteMarkdownCodec.encode(NoteMarkdownCodec.decode(source));
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => AppProvider(),
      child: MaterialApp(
          home: NoteDetailPage(note: note.copyWith(content: saved))),
    ));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_box_outline_blank), findsOneWidget);
    expect(find.byIcon(Icons.check_box), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
