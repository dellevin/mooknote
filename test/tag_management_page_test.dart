import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/pages/settings/tag_management_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TagProvider extends AppProvider {
  final bool hasChildren;

  _TagProvider({this.hasChildren = true});

  @override
  Future<List<Map<String, dynamic>>> getTags(String type,
      {bool excludeHidden = false}) async {
    return [
      {'id': '$type-root', 'name': '根标签', 'parent_id': '', 'type': type},
      if (hasChildren) ...[
        {
          'id': '$type-child',
          'name': '子标签',
          'parent_id': '$type-root',
          'type': type
        },
        {
          'id': '$type-leaf',
          'name': '末级标签',
          'parent_id': '$type-child',
          'type': type
        },
      ],
    ];
  }
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  Future<void> pumpPage(WidgetTester tester, {bool hasChildren = true}) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>(
        create: (_) => _TagProvider(hasChildren: hasChildren),
        child: const MaterialApp(home: TagManagementPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('app bar collapses and expands all nested levels',
      (tester) async {
    await pumpPage(tester);
    expect(find.text('末级标签'), findsOneWidget);
    expect(find.byTooltip('全部展开'), findsNothing);
    expect(
        find.ancestor(
            of: find.byTooltip('全部收起'), matching: find.byType(AppBar)),
        findsOneWidget);

    await tester.tap(find.byTooltip('全部收起'));
    await tester.pumpAndSettle();
    expect(find.text('根标签'), findsOneWidget);
    expect(find.text('子标签'), findsNothing);
    expect(find.text('末级标签'), findsNothing);
    expect(find.byTooltip('全部收起'), findsNothing);
    expect(find.byTooltip('全部展开'), findsOneWidget);

    // 单独展开根节点后，子节点仍保持收起，验证所有层级均已折叠。
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.text('子标签'), findsOneWidget);
    expect(find.text('末级标签'), findsNothing);

    await tester.tap(find.byTooltip('全部展开'));
    await tester.pumpAndSettle();
    expect(find.text('子标签'), findsOneWidget);
    expect(find.text('末级标签'), findsOneWidget);
    expect(find.byTooltip('全部展开'), findsNothing);
    expect(find.byTooltip('全部收起'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bulk expansion only changes the current media type',
      (tester) async {
    await pumpPage(tester);
    await tester.tap(find.byTooltip('全部收起'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('影视类型'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('书籍类型'));
    await tester.pumpAndSettle();
    expect(find.text('末级标签'), findsOneWidget);

    expect(find.byTooltip('全部收起'), findsOneWidget);
    await tester.tap(find.byTooltip('全部收起'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('全部展开'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('书籍类型'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('影视类型'));
    await tester.pumpAndSettle();
    expect(find.text('根标签'), findsOneWidget);
    expect(find.text('子标签'), findsNothing);
  });

  for (final width in [320.0, 411.4]) {
    testWidgets('search animation fits a $width pixel toolbar', (tester) async {
      await pumpPage(tester);
      await tester.binding.setSurfaceSize(Size(width, 800));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('搜索'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(tester.takeException(), isNull);
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull);
      }
      expect(find.byTooltip('全部收起'), findsOneWidget);
    });
  }

  testWidgets('flat tags disable bulk expansion actions', (tester) async {
    await pumpPage(tester, hasChildren: false);
    expect(find.byTooltip('全部展开'), findsNothing);
    final button = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.unfold_less),
    );
    expect(button.onPressed, isNull);
    expect(tester.takeException(), isNull);
  });
}
