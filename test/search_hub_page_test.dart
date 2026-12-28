import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/pages/online_search/bangumi_search_page.dart';
import 'package:mooknote/pages/online_search/search_hub_page.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('online sources follow the selected category and can be filtered',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    await UserPrefs().setLastSearchMode(5);

    await tester.pumpWidget(const MaterialApp(home: SearchHubPage()));
    await tester.pumpAndSettle();

    expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('本地'),
        ),
        findsOneWidget);
    expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('在线'),
        ),
        findsOneWidget);
    expect(find.text('搜索添加'), findsNothing);
    expect(find.text('豆瓣'), findsOneWidget);
    expect(find.text('微信读书'), findsNothing);
    expect(find.text('影视'), findsOneWidget);
    expect(find.text('阅读'), findsOneWidget);
    expect(find.text('游戏'), findsOneWidget);

    await tester.tap(find.text('阅读'));
    await tester.pumpAndSettle();
    expect(find.text('微信读书'), findsOneWidget);
    expect(find.text('豆瓣'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('search-source-filter')),
      '微信读书',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-source-book-weread')),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey('search-source-book-douban')), findsNothing);
    expect(find.text('Bangumi'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('search-source-filter')),
      '',
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('search-source-book-bangumi')),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<BangumiSearchPageBody>(find.byType(BangumiSearchPageBody))
          .initialTypeFilter,
      1,
    );

    await tester.tap(find.byTooltip('返回搜索来源'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('search-source-book-weread')),
    );
    await tester.pumpAndSettle();
    expect(find.text('搜索微信读书书籍...'), findsOneWidget);

    await tester.tap(find.byTooltip('返回搜索来源'));
    await tester.pumpAndSettle();
    expect(find.text('阅读'), findsOneWidget);
  });
}
