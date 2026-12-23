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

  testWidgets('disposes the least recently used page above the retention limit',
      (tester) async {
    final disposed = <String>[];

    Widget app(int index) => MaterialApp(
          home: LazyIndexedStack(
            index: index,
            maxRetainedEntries: 2,
            entries: [
              for (final label in ['first', 'second', 'third'])
                LazyStackEntry(
                  id: label,
                  child: _Probe(
                    label: label,
                    onInit: () {},
                    onDispose: () => disposed.add(label),
                  ),
                ),
            ],
          ),
        );

    await tester.pumpWidget(app(0));
    await tester.pumpWidget(app(1));
    await tester.pumpWidget(app(2));

    expect(disposed, ['first']);
    expect(find.text('third').hitTestable(), findsOneWidget);
  });

  testWidgets('keeps a pinned page and releases heavy pages on return',
      (tester) async {
    final disposed = <String>[];

    Widget app(int index) => MaterialApp(
          home: LazyIndexedStack(
            index: index,
            maxRetainedEntries: 2,
            alwaysRetainedIds: const {'home'},
            entries: [
              for (final label in ['home', 'journal', 'profile'])
                LazyStackEntry(
                  id: label,
                  child: _Probe(
                    label: label,
                    onInit: () {},
                    onDispose: () => disposed.add(label),
                  ),
                ),
            ],
          ),
        );

    await tester.pumpWidget(app(0));
    await tester.pumpWidget(app(1));
    await tester.pumpWidget(app(2));
    expect(disposed, ['journal']);

    await tester.pumpWidget(app(0));
    expect(disposed, ['journal', 'profile']);
    expect(find.text('home').hitTestable(), findsOneWidget);
  });
}

class _Probe extends StatefulWidget {
  final String label;
  final VoidCallback onInit;
  final VoidCallback? onDispose;

  const _Probe({
    required this.label,
    required this.onInit,
    this.onDispose,
  });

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
  void dispose() {
    widget.onDispose?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(child: Text(widget.label));
}
