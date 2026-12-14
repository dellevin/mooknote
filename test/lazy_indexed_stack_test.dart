import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/widgets/lazy_indexed_stack.dart';

void main() {
  testWidgets('builds pages lazily, keeps state, and paints only current page',
      (tester) async {
    var firstInitializations = 0;
    var secondInitializations = 0;

    Widget app(int index) => MaterialApp(
          home: LazyIndexedStack(
            index: index,
            entries: [
              LazyStackEntry(
                id: 'first',
                child: _Probe(
                  label: 'first page',
                  onInit: () => firstInitializations++,
                ),
              ),
              LazyStackEntry(
                id: 'second',
                child: _Probe(
                  label: 'second page',
                  onInit: () => secondInitializations++,
                ),
              ),
            ],
          ),
        );

    await tester.pumpWidget(app(0));
    expect(firstInitializations, 1);
    expect(secondInitializations, 0);
    expect(find.text('first page').hitTestable(), findsOneWidget);

    await tester.pumpWidget(app(1));
    expect(firstInitializations, 1);
    expect(secondInitializations, 1);
    expect(find.byType(AnimatedOpacity), findsNothing);
    expect(find.text('first page').hitTestable(), findsNothing);
    expect(find.text('second page').hitTestable(), findsOneWidget);

    await tester.pumpWidget(app(0));
    expect(firstInitializations, 1);
    expect(secondInitializations, 1);
    expect(find.text('first page').hitTestable(), findsOneWidget);
    expect(find.text('second page').hitTestable(), findsNothing);
  });
}

class _Probe extends StatefulWidget {
  final String label;
  final VoidCallback onInit;

  const _Probe({required this.label, required this.onInit});

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => Center(child: Text(widget.label));
}
