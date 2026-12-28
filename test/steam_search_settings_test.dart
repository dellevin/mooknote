import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/pages/online_search/steam_settings_page.dart';
import 'package:mooknote/utils/search_sources.dart';
import 'package:mooknote/utils/user_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Steam source can be disabled from its settings', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();

    await tester.pumpWidget(const MaterialApp(home: SteamSettingsPage()));
    final toggle = find.byType(Switch);
    expect(tester.widget<Switch>(toggle).value, isTrue);
    expect(SearchSources.availableFor('game').any((s) => s.id == 'steam'),
        isTrue);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(UserPrefs().steamSearchEnabled, isFalse);
    expect(SearchSources.availableFor('game').any((s) => s.id == 'steam'),
        isFalse);
  });
}
