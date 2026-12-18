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
}
