import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/widgets/note_editor.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({'languageMode': 1});
    await UserPrefs.init();
  });

  Future<GlobalKey<NoteEditorState>> pumpEditor(WidgetTester tester,
      {String text = '文字内容'}) async {
    final key = GlobalKey<NoteEditorState>();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: NoteEditor(key: key, initialContent: text)))));
    await tester.pumpAndSettle();
    return key;
  }

  testWidgets('new note uses the requested hint and compact body font', (tester) async {
    await pumpEditor(tester, text: '');
    var editor = tester.widget<quill.QuillEditor>(find.byType(quill.QuillEditor));
    expect(editor.config.placeholder, 'MookNote记录生活中的每一份思考与感动。');
    expect(editor.config.customStyles!.placeHolder!.style.fontSize, 14);
    expect(editor.config.customStyles!.paragraph!.style.fontSize, 14);
    editor.controller.replaceText(0, 0, '记录今天', const TextSelection.collapsed(offset: 4));
    await tester.pump(const Duration(milliseconds: 250));
    editor = tester.widget<quill.QuillEditor>(find.byType(quill.QuillEditor));
    expect(editor.config.customStyles!.paragraph!.style.fontSize, 14);
    expect(editor.controller.document.toPlainText(), '记录今天${String.fromCharCode(10)}');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('formatting preserves selected words and supports undo redo',
      (tester) async {
    final key = await pumpEditor(tester);
    final controller = tester
        .widget<quill.QuillEditor>(find.byType(quill.QuillEditor))
        .controller;
    controller.updateSelection(
        const TextSelection(baseOffset: 0, extentOffset: 2),
        quill.ChangeSource.local);
    key.currentState!.toggleFormat('bold');
    await tester.pump(const Duration(milliseconds: 250));
    expect(key.currentState!.markdown, contains('**文字**内容'));
    expect(controller.document.toPlainText(), '文字内容\n');
    expect(key.currentState!.isActive('bold'), isTrue);
    key.currentState!.undo();
    await tester.pump(const Duration(milliseconds: 250));
    expect(key.currentState!.markdown, isNot(contains('**')));
    key.currentState!.redo();
    await tester.pump(const Duration(milliseconds: 250));
    expect(key.currentState!.markdown, contains('**文字**'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('immediate read includes text before debounce', (tester) async {
    final key = await pumpEditor(tester, text: '');
    final controller = tester
        .widget<quill.QuillEditor>(find.byType(quill.QuillEditor))
        .controller;
    controller.replaceText(
        0, 0, '刚输入', const TextSelection.collapsed(offset: 3));
    expect(key.currentState!.markdown, contains('刚输入'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('unchanged Markdown stays byte-for-byte intact', (tester) async {
    const text = '**原文**\n\n---\n\n![说明](missing.png "标题")';
    final key = await pumpEditor(tester, text: text);
    expect(key.currentState!.markdown, text);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('complex Markdown falls back without discarding formatting',
      (tester) async {
    const text = '> # 引用中的标题\n\n<div>保留 HTML</div>';
    final key = await pumpEditor(tester, text: text);
    expect(key.currentState!.isReady, isFalse);
    expect(find.byType(TextField), findsOneWidget);
    expect(key.currentState!.markdown, text);
    await tester.enterText(find.byType(TextField), '$text\n新增');
    expect(key.currentState!.markdown, '$text\n新增');
    await tester.pumpWidget(const SizedBox());
  });

  for (final format in ['bullet', 'ordered', 'check', 'quote', 'codeBlock']) {
    testWidgets('$format and heading format paragraphs without deleting text',
        (tester) async {
      final key = await pumpEditor(tester);
      key.currentState!.toggleFormat(format);
      await tester.pump(const Duration(milliseconds: 250));
      expect(key.currentState!.isActive(format), isTrue);
      expect(key.currentState!.markdown, contains('文字内容'));
      key.currentState!.cycleHeading();
      await tester.pump(const Duration(milliseconds: 250));
      expect(key.currentState!.markdown, contains('# 文字内容'));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
