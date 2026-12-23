import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/widgets/genre_selector_page.dart';

void main() {
  testWidgets('many selected items remain scrollable without hiding options',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GenreSelectorPage(
            title: '选择主演',
            existingTags: const ['候选人员'],
            initialSelected: List.generate(40, (index) => '已选人员$index'),
            bottomSheet: true,
          ),
        ),
      ),
    );
    await tester.pump();

    final selectedScroll = find.descendant(
      of: find.byType(GenreSelectorPage),
      matching: find.byType(SingleChildScrollView),
    );
    expect(selectedScroll, findsOneWidget);
    expect(tester.getSize(selectedScroll).height, lessThanOrEqualTo(136));
    expect(find.text('候选人员').hitTestable(), findsOneWidget);

    final firstSelected = find.text('已选人员39');
    final initialTop = tester.getTopLeft(firstSelected).dy;
    await tester.drag(selectedScroll, const Offset(0, -100));
    await tester.pump();

    expect(tester.getTopLeft(firstSelected).dy, lessThan(initialTop));
    expect(find.text('候选人员').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
