import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/providers/app_provider.dart';
import 'package:mooknote/widgets/duration_picker.dart';
import 'package:provider/provider.dart';

void main() {
  Future<void> openPicker(
    WidgetTester tester, {
    required ValueChanged<int?> onResult,
    required int initialMinutes,
    bool showDays = false,
  }) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppProvider(),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async => onResult(
                    await DurationPicker.showManual(
                      context: context,
                      initialMinutes: initialMinutes,
                      showDays: showDays,
                    ),
                  ),
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
  }

  testWidgets('movie duration accepts hours and minutes manually',
      (tester) async {
    int? result;
    await openPicker(
      tester,
      initialMinutes: 0,
      onResult: (value) => result = value,
    );

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.at(0), '2');
    await tester.enterText(fields.at(1), '30');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(result, 150);
  });

  testWidgets('book duration converts days hours and minutes', (tester) async {
    int? result;
    await openPicker(
      tester,
      initialMinutes: 1500,
      showDays: true,
      onResult: (value) => result = value,
    );

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(3));
    expect(tester.widget<TextField>(fields.at(0)).controller!.text, '1');
    expect(tester.widget<TextField>(fields.at(1)).controller!.text, '1');
    expect(tester.widget<TextField>(fields.at(2)).controller!.text, '');

    await tester.enterText(fields.at(0), '2');
    await tester.enterText(fields.at(1), '3');
    await tester.enterText(fields.at(2), '15');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(result, 3075);
  });
}
