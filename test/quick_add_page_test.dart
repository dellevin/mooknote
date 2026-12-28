import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/pages/quick_add/quick_add_page.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('quick add uses an editable multiline text area', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? {'text': '分享内容 https://example.com/first 其他文字'}
          : null,
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(
      const MaterialApp(home: QuickAddPage()),
    );

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.keyboardType, TextInputType.multiline);
    expect(field.textInputAction, TextInputAction.newline);
    expect(field.minLines, 2);
    expect(field.maxLines, 6);
    expect(field.onSubmitted, isNull);
    expect(field.decoration?.prefixIcon, isNull);
    expect(field.decoration?.suffixIcon, isNull);
    expect(find.text('搜索添加'), findsNothing);
    expect(find.text('支持以下来源的链接'), findsOneWidget);

    final pasteButton = find.byKey(const ValueKey('quick-add-paste'));
    expect(pasteButton, findsOneWidget);
    expect(tester.getSize(pasteButton), const Size(42, 42));

    await tester.enterText(find.byType(TextField), '这段内容还需要继续编辑');
    expect(find.text('这段内容还需要继续编辑'), findsOneWidget);

    await tester.tap(pasteButton);
    await tester.pump();
    expect(find.text('https://example.com/first'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
