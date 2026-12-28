import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mooknote/pages/quick_add/quick_add_rules_page.dart';
import 'package:mooknote/services/quick_add_local_rule_store.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/local_rule_code_editor.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  Future<void> openEditor(WidgetTester tester,
      {QuickAddLocalRule? rule}) async {
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      return Scaffold(
          body: TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => QuickAddRuleEditorPage(rule: rule),
        )),
        child: const Text('open'),
      ));
    })));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('blank name never mounts the script editor', (tester) async {
    await openEditor(tester);
    expect(find.byType(LocalRuleCodeEditor), findsNothing);
    await tester.enterText(find.byType(TextFormField), '   ');
    await tester.tap(find.text('开始编写脚本'));
    await tester.pumpAndSettle();
    expect(find.text('请先填写规则名称'), findsOneWidget);
    expect(find.byType(LocalRuleCodeEditor), findsNothing);
    await tester.enterText(find.byType(TextFormField), '  我的规则  ');
    await tester.tap(find.text('开始编写脚本'));
    await tester.pumpAndSettle();
    expect(find.byType(LocalRuleCodeEditor), findsOneWidget);
    expect(find.text('我的规则'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('legacy unnamed rule is also gated', (tester) async {
    await openEditor(tester,
        rule: const QuickAddLocalRule(
            id: 'old', name: ' ', script: 'return {};'));
    expect(find.byType(LocalRuleCodeEditor), findsNothing);
  });

  testWidgets('rename rejects whitespace and preserves code', (tester) async {
    await openEditor(tester,
        rule: const QuickAddLocalRule(
            id: '1', name: '规则', script: 'return {title: "test"};'));
    await tester.tap(find.byTooltip('重命名规则'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), ' ');
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(find.text('请先填写规则名称'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '新名字');
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(find.text('新名字'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'return {title: "test"};');
  });

  testWidgets(
      'symbol insertion, caret movement and indentation preserve selection',
      (tester) async {
    await openEditor(tester,
        rule: const QuickAddLocalRule(id: '1', name: '规则', script: 'abc'));
    final controller =
        tester.widget<TextField>(find.byType(TextField)).controller!;
    controller.selection = const TextSelection(baseOffset: 1, extentOffset: 2);
    await tester.tap(find.text('{}'));
    await tester.pump();
    expect(controller.text, 'a{}c');
    expect(controller.selection.baseOffset, 2);
    await tester.tap(find.byTooltip('插入缩进'));
    await tester.pump();
    expect(controller.text, 'a{  }c');
    await tester.tap(find.byTooltip('光标左移'));
    await tester.pump();
    expect(controller.selection.baseOffset, 3);
  });

  testWidgets('unsaved back can continue, then save and leave', (tester) async {
    await openEditor(tester,
        rule: const QuickAddLocalRule(id: '1', name: '规则', script: 'old'));
    await tester.enterText(find.byType(TextField), 'return {title: "test"};\n');
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的修改？'), findsOneWidget);
    await tester.tap(find.text('继续编辑'));
    await tester.pumpAndSettle();
    expect(find.byType(LocalRuleCodeEditor), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存并离开'));
    await tester.pumpAndSettle();
    expect(find.byType(LocalRuleCodeEditor), findsNothing);
    final rule = QuickAddLocalRuleStore().getAll().single;
    expect(rule.name, '规则');
    expect(rule.script, 'return {title: "test"};\n');
  });

  testWidgets('narrow screen with keyboard and long lines has no overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.reset);
    await openEditor(tester,
        rule: QuickAddLocalRule(
            id: '1',
            name: '规则',
            script:
                List.filled(100, 'const title = "${'x' * 200}";').join('\n')));
    expect(tester.takeException(), isNull);
    await tester.dragFrom(const Offset(180, 220), const Offset(0, -100));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.scrollController!.offset, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('undo and redo restore typed edits', (tester) async {
    await openEditor(tester,
        rule: const QuickAddLocalRule(id: '1', name: '规则', script: 'old'));
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    // Flutter groups native undo entries over a 500 ms interval.
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), 'new');
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip('撤销'));
    await tester.pumpAndSettle();
    final controller =
        tester.widget<TextField>(find.byType(TextField)).controller!;
    expect(controller.text, 'old');
    await tester.tap(find.byTooltip('重做'));
    await tester.pumpAndSettle();
    expect(controller.text, 'new');
  });

  testWidgets('discard does not save and empty scripts cannot save',
      (tester) async {
    await openEditor(tester,
        rule: const QuickAddLocalRule(id: '1', name: '规则', script: 'old'));
    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('规则名称和解析脚本不能为空'), findsOneWidget);
    expect(QuickAddLocalRuleStore().getAll(), isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的修改？'), findsOneWidget);
    await tester.tap(find.text('放弃修改'));
    await tester.pumpAndSettle();
    expect(find.byType(LocalRuleCodeEditor), findsNothing);
    expect(QuickAddLocalRuleStore().getAll(), isEmpty);
  });

  testWidgets('highlighting preserves source and IME composing text',
      (tester) async {
    final controller = LocalRuleCodeController(
        text: 'const title = "测试"; // note\nreturn {title};');
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: LocalRuleCodeEditor(controller: controller))));
    final context = tester.element(find.byType(TextField));
    expect(
        controller
            .buildTextSpan(context: context, withComposing: true)
            .toPlainText(),
        controller.text);
    controller.value = const TextEditingValue(
        text: '中文',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2));
    await tester.pump();
    expect(
        controller
            .buildTextSpan(context: context, withComposing: true)
            .toPlainText(),
        '中文');
    expect(tester.takeException(), isNull);
  });
}
