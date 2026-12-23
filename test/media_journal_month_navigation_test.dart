import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/models/data_models.dart';
import 'package:mooknote/pages/explore/media_journal_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _JournalProvider extends AppProvider {
  @override
  Future<List<MovieEpisode>> getAllMovieEpisodes() async => [];

  @override
  Future<List<BookChapter>> getAllBookChapters() async => [];

  @override
  Future<List<GameLevel>> getAllGameLevels() async => [];
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
  });

  testWidgets('year view month tap opens that month in calendar',
      (tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final provider = _JournalProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MaterialApp(home: MediaJournalPage()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('年'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final now = DateTime.now();
    final targetMonth = now.month == 1 ? 6 : 1;
    await tester.tap(find.text('$targetMonth月'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('${now.year}年$targetMonth月'), findsOneWidget);
    final pageView = tester.widget<PageView>(find.byType(PageView));
    expect(pageView.controller, isNotNull);
    expect(pageView.controller!.initialPage,
        10000 + (now.year - now.year) * 12 + (targetMonth - now.month));
    expect(pageView.controller!.page,
        10000 + (targetMonth - now.month).toDouble());

    await tester.tap(find.text('年'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('月'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final toggledPageView = tester.widget<PageView>(find.byType(PageView));
    expect(toggledPageView.controller!.page,
        10000 + (targetMonth - now.month).toDouble());

    await tester.pump(const Duration(seconds: 3));
  });
}
