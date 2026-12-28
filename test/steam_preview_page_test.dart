import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:mooknote/pages/online_search/steam_preview_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/services/steam_service.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('preview lets the user choose a game status before adding',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    String? addedStatus;

    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => AppProvider(),
      child: MaterialApp(
        home: SteamPreviewPage(
          item: const SteamSearchItem(appid: 1, title: 'Example Game'),
          prefill: const {'title': 'Example Game'},
          onAdd: (status) async {
            addedStatus = status;
            return false;
          },
        ),
      ),
    ));

    expect(find.text('Example Game'), findsWidgets);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('在玩'));

    expect(addedStatus, 'playing');
  });
}
