import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/note/note_form_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Notes extends AppProvider {
  final added = <Note>[];
  final updated = <Note>[];
  bool fail = false;
  Completer<void>? gate;
  @override
  Future<void> addNote(Note note) async {
    if (fail) throw StateError('save failed');
    added.add(note);
    await gate?.future;
  }

  @override
  Future<void> updateNote(Note note) async {
    if (fail) throw StateError('save failed');
    updated.add(note);
    await gate?.future;
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({'languageMode': 1});
    await UserPrefs.init();
  });
  final now = DateTime(2026, 12, 18);
  final existing = Note(
      id: 'existing',
      title: '旧标题',
      content: '旧正文',
      createdAt: now,
      updatedAt: now,
      isPinned: true);

  Future<_Notes> pumpPage(WidgetTester tester,
      {Note? note, double scale = 1}) async {
    final provider = _Notes();
    addTearDown(provider.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!),
          home: const Scaffold(body: Text('首页')),
          routes: {'/edit': (_) => NoteFormPage(note: note)},
        )));
    tester.state<NavigatorState>(find.byType(Navigator)).pushNamed('/edit');
    await tester.pumpAndSettle();
    return provider;
  }

  quill.QuillController controller(WidgetTester tester) => tester
      .widget<quill.QuillEditor>(find.byType(quill.QuillEditor))
      .controller;

  Future<void> autoSave(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
  }

  testWidgets('new note autosaves repeatedly using one stable ID',
      (tester) async {
    final provider = await pumpPage(tester);
    final editor = controller(tester);
    editor.replaceText(0, 0, '第一版', const TextSelection.collapsed(offset: 3));
    await autoSave(tester);
    expect(provider.added.length, 1);
    editor.replaceText(3, 0, '第二版', const TextSelection.collapsed(offset: 6));
    await autoSave(tester);
    expect(provider.updated.length, 1);
    expect(provider.updated.single.id, provider.added.single.id);
    expect(provider.updated.single.content, contains('第一版第二版'));
    expect(find.text('已保存'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('manual save captures input before Markdown debounce',
      (tester) async {
    final provider = await pumpPage(tester);
    controller(tester)
        .replaceText(0, 0, '立即保存', const TextSelection.collapsed(offset: 4));
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(provider.added.single.content, contains('立即保存'));
    expect(find.byType(NoteFormPage), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('existing note can clear all content without losing the edit',
      (tester) async {
    final provider = await pumpPage(tester, note: existing);
    await tester.enterText(find.byType(TextField), '');
    controller(tester)
        .replaceText(0, 3, '', const TextSelection.collapsed(offset: 0));
    await autoSave(tester);
    expect(provider.updated.single.content, '');
    expect(provider.updated.single.title, '');
    expect(provider.updated.single.isPinned, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('failed leave-save keeps editor open and retry saves',
      (tester) async {
    final provider = await pumpPage(tester, note: existing);
    provider.fail = true;
    await tester.enterText(find.byType(TextField), '修改标题');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('确认离开'), findsOneWidget);
    await tester.tap(find.widgetWithText(ElevatedButton, '保存'));
    await tester.pumpAndSettle();
    expect(find.byType(NoteFormPage), findsOneWidget);
    expect(find.text('自动保存失败，请重试'), findsOneWidget);
    provider.fail = false;
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(provider.updated.single.title, '修改标题');
    expect(find.byType(NoteFormPage), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('changes during a pending save are persisted serially',
      (tester) async {
    final provider = await pumpPage(tester);
    provider.gate = Completer<void>();
    await tester.enterText(find.byType(TextField), '第一版');
    await autoSave(tester);
    expect(provider.added.length, 1);
    await tester.enterText(find.byType(TextField), '第二版');
    await autoSave(tester);
    expect(provider.updated, isEmpty);
    provider.gate!.complete();
    await tester.pump();
    await tester.pump();
    expect(provider.updated.single.title, '第二版');
    expect(provider.updated.single.id, provider.added.single.id);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('toolbar formats the current selection and keeps editor focus',
      (tester) async {
    await pumpPage(tester, note: existing);
    final editor =
        tester.widget<quill.QuillEditor>(find.byType(quill.QuillEditor));
    editor.focusNode.requestFocus();
    await tester.pump();
    editor.controller.updateSelection(
        const TextSelection(baseOffset: 0, extentOffset: 2),
        quill.ChangeSource.local);
    await tester.pump();
    await tester.tap(find.byTooltip('粗体'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(editor.focusNode.hasFocus, isTrue);
    expect(editor.controller.document.toPlainText(),
        '旧正文${String.fromCharCode(10)}');
    final button = tester.widget<IconButton>(find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == '粗体'));
    expect(button.isSelected, isTrue);
    expect(
        tester
            .widget<IconButton>(find.byWidgetPredicate(
                (widget) => widget is IconButton && widget.tooltip == '撤销'))
            .onPressed,
        isNotNull);
    // Simulate the keyboard reducing the available document viewport.
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    expect(
        tester.getBottomLeft(find.byTooltip('收起键盘')).dy,
        lessThanOrEqualTo(
            tester.view.physicalSize.height / tester.view.devicePixelRatio -
                280 / tester.view.devicePixelRatio));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('selected words remain intact after inserting a link',
      (tester) async {
    final provider = await pumpPage(tester, note: existing);
    final editor = controller(tester);
    editor.updateSelection(const TextSelection(baseOffset: 0, extentOffset: 2),
        quill.ChangeSource.local);
    await tester.pump();
    // Reveal the less frequently used tools by scrolling the format strip.
    await tester.drag(
        find.byType(SingleChildScrollView).last, const Offset(-350, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('链接'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'https://example.com');
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    await autoSave(tester);
    expect(provider.updated.single.content,
        contains('[旧正](https://example.com)文'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('removing a tag triggers autosave', (tester) async {
    final provider =
        await pumpPage(tester, note: existing.copyWith(tags: ['待读']));
    await tester.tap(find.byIcon(Icons.close));
    await autoSave(tester);
    expect(provider.updated.single.tags, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('discard before debounce does not save behind the leave dialog',
      (tester) async {
    final provider = await pumpPage(tester);
    controller(tester)
        .replaceText(0, 0, '不保存', const TextSelection.collapsed(offset: 3));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    expect(provider.added, isEmpty);
    await tester.tap(find.text('丢弃'));
    await tester.pumpAndSettle();
    expect(find.byType(NoteFormPage), findsNothing);
    expect(provider.added, isEmpty);
  });

  testWidgets('narrow layout and large text fit after autosave',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final provider = await pumpPage(tester, scale: 2);
    provider.fail = true;
    await tester.enterText(find.byType(TextField), '标题');
    await autoSave(tester);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
