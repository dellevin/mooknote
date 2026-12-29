import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';

enum MediaDataScope { movies, books, notes, games, people, media, all }

/// Loads complete media collections only while a feature requires aggregate data.
class MediaDataLoader extends StatefulWidget {
  final MediaDataScope scope;
  final Widget child;
  final bool enabled;
  final Widget? loadingWidget;

  const MediaDataLoader({
    super.key,
    required this.scope,
    required this.child,
    this.enabled = true,
    this.loadingWidget,
  });

  @override
  State<MediaDataLoader> createState() => _MediaDataLoaderState();
}

class _MediaDataLoaderState extends State<MediaDataLoader> {
  Future<void>? _loadFuture;
  MediaDataLease? _lease;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    if (widget.enabled) _loadFuture = _load();
  }

  @override
  void didUpdateWidget(MediaDataLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled == widget.enabled &&
        oldWidget.scope == widget.scope) {
      return;
    }

    _release();
    if (widget.enabled) _loadFuture = _load();
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  Set<MediaDataDomain> _domains(MediaDataScope scope) => switch (scope) {
        MediaDataScope.movies => {MediaDataDomain.movies},
        MediaDataScope.books => {MediaDataDomain.books},
        MediaDataScope.notes => {MediaDataDomain.notes},
        MediaDataScope.games => {MediaDataDomain.games},
        MediaDataScope.people => {MediaDataDomain.people},
        MediaDataScope.media => {
            MediaDataDomain.movies,
            MediaDataDomain.books,
            MediaDataDomain.notes,
            MediaDataDomain.games,
          },
        MediaDataScope.all => MediaDataDomain.values.toSet(),
      };

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    final lease = await context
        .read<AppProvider>()
        .acquireMediaData(_domains(widget.scope));
    if (!mounted || generation != _loadGeneration || !widget.enabled) {
      lease.release();
      return;
    }
    _lease = lease;
  }

  void _release() {
    _loadGeneration++;
    _lease?.release();
    _lease = null;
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
              onPressed: () {
                _release();
                setState(() => _loadFuture = _load());
              },
              icon: const Icon(Icons.refresh),
            ),
          );
        }
        return widget.loadingWidget ??
            const Center(child: CircularProgressIndicator());
      },
    );
  }
}
