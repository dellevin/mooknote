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

  /// Maximum number of visited pages kept mounted. Null keeps every visited
  /// page, matching the original behavior.
  final int? maxRetainedEntries;

  /// Entries that remain mounted while another page is selected. When a
  /// pinned entry is current, non-pinned entries are released immediately.
  final Set<Object> alwaysRetainedIds;

  const LazyIndexedStack({
    super.key,
    required this.index,
    required this.entries,
    this.maxRetainedEntries,
    this.alwaysRetainedIds = const {},
  })  : assert(entries.length > 0),
        assert(maxRetainedEntries == null || maxRetainedEntries > 0),
        assert(maxRetainedEntries == null ||
            alwaysRetainedIds.length <= maxRetainedEntries);

  @override
  State<LazyIndexedStack> createState() => _LazyIndexedStackState();
}

class _LazyIndexedStackState extends State<LazyIndexedStack> {
  final List<Object> _retained = [];

  int get _safeIndex => widget.index.clamp(0, widget.entries.length - 1);

  void _recordCurrentEntry() {
    final validIds = widget.entries.map((entry) => entry.id).toSet();
    _retained.removeWhere((id) => !validIds.contains(id));

    final pinnedIds = widget.alwaysRetainedIds.intersection(validIds);
    for (final id in pinnedIds) {
      if (!_retained.contains(id)) _retained.add(id);
    }

    final currentId = widget.entries[_safeIndex].id;
    _retained
      ..remove(currentId)
      ..add(currentId);

    final configuredLimit = widget.maxRetainedEntries;
    final limit =
        pinnedIds.contains(currentId) ? pinnedIds.length : configuredLimit;
    if (limit != null) {
      while (_retained.length > limit) {
        final removable = _retained.indexWhere(
          (id) => !pinnedIds.contains(id) && id != currentId,
        );
        if (removable == -1) break;
        _retained.removeAt(removable);
      }
    }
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

    // Keep one stable slot per entry. Evicted slots contain only a placeholder,
    // so retained states do not get recreated when an older sibling is removed.
    return IndexedStack(
      index: _safeIndex,
      sizing: StackFit.expand,
      children: [
        for (final entry in widget.entries)
          TickerMode(
            key: ValueKey(entry.id),
            enabled: entry.id == currentId,
            child: _retained.contains(entry.id)
                ? entry.child
                : const SizedBox.shrink(),
          ),
      ],
    );
  }
}
