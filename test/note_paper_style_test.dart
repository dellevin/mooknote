import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/note/note_detail_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:mooknote/widgets/note_paper_style.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({'languageMode': 1});
    await UserPrefs.init();
  });

  final now = DateTime(2026, 12, 18);
  final note = Note(
      id: 'paper-note',
      title: '留下今天的思考',
      content: ['- [ ] 未完成', '', '- [x] 已完成'].join(String.fromCharCode(10)),
      createdAt: now,
      updatedAt: now);

  Future<void> pumpPage(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
    double scale = 1,
  }) async {
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => AppProvider(),
      child: MaterialApp(
        theme: ThemeData(brightness: brightness),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!),
        home: NoteDetailPage(note: note),
      ),
    ));
    await tester.pumpAndSettle();
  }

  NotePaperStyle currentStyle(WidgetTester tester) =>
      tester.widget<NotePaperSurface>(find.byType(NotePaperSurface)).style;

  testWidgets(
      'app bar opens exactly three paper previews and close leaves style unchanged',
      (tester) async {
    await pumpPage(tester);
    final trigger = find.byTooltip('纸张样式');
    expect(find.ancestor(of: trigger, matching: find.byType(AppBar)),
        findsOneWidget);
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    expect(find.byType(NotePaperSurface), findsNWidgets(4));
    for (final style in NotePaperStyle.values) {
      expect(find.byKey(ValueKey('note-paper-option-${style.name}')),
          findsOneWidget);
    }
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(currentStyle(tester), NotePaperStyle.plain);
    expect(UserPrefs().notePaperStyle, 0);
  });

  testWidgets('selection applies immediately, persists and survives reopening',
      (tester) async {
    await pumpPage(tester);
    for (final style in [
      NotePaperStyle.warm,
      NotePaperStyle.ruled,
      NotePaperStyle.plain
    ]) {
      await tester.tap(find.byTooltip('纸张样式'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('note-paper-option-${style.name}')));
      await tester.pumpAndSettle();
      expect(currentStyle(tester), style);
      expect(UserPrefs().notePaperStyle, style.index);
      // Paper switching does not replace the Markdown renderer or its task syntax.
      expect(find.byIcon(Icons.check_box_outline_blank), findsOneWidget);
      expect(find.byIcon(Icons.check_box), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await pumpPage(tester);
      expect(currentStyle(tester), style);
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets('paper chooser fits narrow screen and large text: $brightness',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await pumpPage(tester, brightness: brightness, scale: 2);
      for (final style in NotePaperStyle.values) {
        await tester.tap(find.byTooltip('纸张样式'));
        await tester.pumpAndSettle();
        final option = find.byKey(ValueKey('note-paper-option-${style.name}'));
        await tester.ensureVisible(option);
        await tester.pumpAndSettle();
        await tester.tap(option);
        await tester.pumpAndSettle();
        expect(currentStyle(tester), style);
        expect(tester.takeException(), isNull);
      }
    });
  }

  test('unknown saved style is bounded to the three supported options',
      () async {
    await UserPrefs().prefs.setInt('notePaperStyle', 99);
    expect(UserPrefs().notePaperStyle, inInclusiveRange(0, 2));
    await UserPrefs().prefs.setInt('notePaperStyle', -1);
    expect(UserPrefs().notePaperStyle, 0);
  });
}
