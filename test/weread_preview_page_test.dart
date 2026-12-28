import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/pages/online_search/weread_preview_page.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mooknote/utils/user_prefs.dart';

void main() {
  testWidgets('WeRead preview lets the user choose a reading status',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await UserPrefs.init();
    String? addedStatus;
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppProvider(),
        child: MaterialApp(
          home: WereadPreviewPage(
            detail: const {'title': 'Example Book', 'author': 'Example Author'},
            coverUrl: '',
            onAdd: (status) async {
              addedStatus = status;
              return false;
            },
          ),
        ),
      ),
    );

    expect(find.text('Example Book'), findsWidgets);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('在读'));

    expect(addedStatus, 'reading');
  });
}
