import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';

enum MediaDataScope { movies, books, notes, games, people, all }

/// Loads complete media collections only for features that require aggregate data.
class MediaDataLoader extends StatefulWidget {
  final MediaDataScope scope;
  final Widget child;
  final bool enabled;

  const MediaDataLoader({
    super.key,
    required this.scope,
    required this.child,
    this.enabled = true,
  });

  @override
  State<MediaDataLoader> createState() => _MediaDataLoaderState();
}

class _MediaDataLoaderState extends State<MediaDataLoader> {
  Future<void>? _loadFuture;

  @override
  void initState() {
    super.initState();
    if (widget.enabled) _loadFuture = _load();
  }

  @override
  void didUpdateWidget(MediaDataLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled &&
        (!oldWidget.enabled || widget.scope != oldWidget.scope)) {
      _loadFuture = _load();
    }
  }

  Future<void> _load() {
    final provider = context.read<AppProvider>();
    return switch (widget.scope) {
      MediaDataScope.movies => provider.ensureMoviesLoaded(),
      MediaDataScope.books => provider.ensureBooksLoaded(),
      MediaDataScope.notes => provider.ensureNotesLoaded(),
      MediaDataScope.games => provider.ensureGamesLoaded(),
      MediaDataScope.people => provider.ensurePeopleLoaded(),
      MediaDataScope.all => provider.ensureAllMediaLoaded(),
    };
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return FutureBuilder<void>(
      future: _loadFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done &&
            !snapshot.hasError) {
          return widget.child;
        }
        if (snapshot.hasError) {
          return Center(
            child: IconButton(
              onPressed: () => setState(() => _loadFuture = _load()),
              icon: const Icon(Icons.refresh),
            ),
          );
        }
        return const Center(child: CircularProgressIndicator());
      },
    );
  }
}
