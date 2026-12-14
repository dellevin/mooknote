import 'package:flutter/material.dart';

/// Keeps visited pages alive while delaying each page's first build until it is
/// selected. Stable [LazyStackEntry.id] values preserve state when entries move.
class LazyStackEntry {
  final Object id;
  final Widget child;

  const LazyStackEntry({required this.id, required this.child});
}

class LazyIndexedStack extends StatefulWidget {
  final int index;
  final List<LazyStackEntry> entries;

  const LazyIndexedStack({
    super.key,
    required this.index,
    required this.entries,
  }) : assert(entries.length > 0);

  @override
  State<LazyIndexedStack> createState() => _LazyIndexedStackState();
}

class _LazyIndexedStackState extends State<LazyIndexedStack> {
  final Set<Object> _visited = {};

  int get _safeIndex => widget.index.clamp(0, widget.entries.length - 1);

  void _recordCurrentEntry() {
    _visited
      ..removeWhere((id) => !widget.entries.any((entry) => entry.id == id))
      ..add(widget.entries[_safeIndex].id);
  }

  @override
  void initState() {
    super.initState();
    _recordCurrentEntry();
  }

  @override
  void didUpdateWidget(covariant LazyIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _recordCurrentEntry();
  }

  @override
  Widget build(BuildContext context) {
    final currentId = widget.entries[_safeIndex].id;
    final visitedEntries = widget.entries
        .where((entry) => _visited.contains(entry.id))
        .toList(growable: false);
    final visibleIndex =
        visitedEntries.indexWhere((entry) => entry.id == currentId);

    // IndexedStack only paints the selected child. Hidden pages remain mounted
    // for state preservation but cannot bleed through during tab switches.
    return IndexedStack(
      index: visibleIndex,
      sizing: StackFit.expand,
      children: [
        for (final entry in visitedEntries)
          TickerMode(
            enabled: entry.id == currentId,
            child: KeyedSubtree(
              key: ValueKey(entry.id),
              child: entry.child,
            ),
          ),
      ],
    );
  }
}
