import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../l10n/app_strings.dart';
import '../models/data_models.dart';
import '../pages/playlist/playlist_detail_page.dart';
import '../utils/slide_up_page_route.dart';
import '../providers/app_provider.dart';
import '../utils/database_error_helper.dart';
import '../utils/user_prefs.dart';
import 'app_overlay.dart';
import 'fade_in_local_image.dart';

Future<void> showAddToPlaylistSheet(
  BuildContext context, {
  required String itemId,
  required String mediaType,
  bool forceFrosted = false,
}) async {
  final selected = await appModalBottomSheet<Playlist>(
    context: context,
    forceFrosted: forceFrosted,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (_) => _AddToPlaylistSheet(itemId: itemId, mediaType: mediaType),
  );
  if (selected != null && context.mounted) {
    await Navigator.of(context).push(SlideUpPageRoute(
      page: PlaylistDetailPage(playlist: selected, initialLayoutStyle: 0),
      withFade: !context.read<AppProvider>().frostedActive,
    ));
  }
}

class _AddToPlaylistSheet extends StatefulWidget {
  final String itemId;
  final String mediaType;

  const _AddToPlaylistSheet({required this.itemId, required this.mediaType});

  @override
  State<_AddToPlaylistSheet> createState() => _AddToPlaylistSheetState();
}

class _AddToPlaylistSheetState extends State<_AddToPlaylistSheet> {
  final _search = TextEditingController();
  final _addedIds = <String>{};
  final _busyIds = <String>{};
  List<Playlist> _playlists = [];
  Map<String, String> _workCovers = {};
  final _memberIds = <String, List<String>>{};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final provider = context.read<AppProvider>();
      await provider.loadPlaylists();
      final playlists = provider.playlists
          .where((p) =>
              !p.isDeleted && (p.type == widget.mediaType || p.type == 'all'))
          .toList();
      final memberships = await Future.wait(
          playlists.map((p) => provider.getPlaylistItemIds(p.id)));
      final needsWorkCovers =
          playlists.any((p) => p.coverPath?.trim().isEmpty ?? true);
      final workCovers = <String, String>{};
      if (needsWorkCovers) {
        final prefs = UserPrefs();
        final hasMixed = playlists.any((p) => p.type == 'all');
        final domains = <MediaDataDomain>{
          if ((widget.mediaType == 'movie' || hasMixed) &&
              !prefs.cloudMovieMode)
            MediaDataDomain.movies,
          if ((widget.mediaType == 'book' || hasMixed) && !prefs.cloudBookMode)
            MediaDataDomain.books,
          if ((widget.mediaType == 'game' || hasMixed) && !prefs.cloudGameMode)
            MediaDataDomain.games,
        };
        final lease =
            domains.isEmpty ? null : await provider.acquireMediaData(domains);
        try {
          void remember(String id, String? path) {
            if (path != null && path.trim().isNotEmpty) workCovers[id] = path;
          }

          if (widget.mediaType == 'movie' || hasMixed) {
            final movies = prefs.cloudMovieMode
                ? await provider.cloudAllMovies()
                : provider.movies;
            for (final movie in movies.where((m) => !m.isDeleted)) {
              remember(movie.id, movie.posterPath);
            }
          }
          if (widget.mediaType == 'book' || hasMixed) {
            final books = prefs.cloudBookMode
                ? await provider.cloudAllBooks()
                : provider.books;
            for (final book in books.where((b) => !b.isDeleted)) {
              remember(book.id, book.coverPath);
            }
          }
          if (widget.mediaType == 'game' || hasMixed) {
            final games = prefs.cloudGameMode
                ? await provider.cloudAllGames()
                : provider.games;
            for (final game in games.where((g) => !g.isDeleted)) {
              remember(game.id, game.coverPath);
            }
          }
        } finally {
          lease?.release();
        }
      }
      if (!mounted) return;
      setState(() {
        _workCovers = workCovers;
        _memberIds.clear();
        for (var i = 0; i < playlists.length; i++) {
          _memberIds[playlists[i].id] = memberships[i];
        }
        _playlists = playlists;
        _addedIds.clear();
        for (var i = 0; i < playlists.length; i++) {
          if (memberships[i].contains(widget.itemId)) {
            _addedIds.add(playlists[i].id);
          }
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = databaseWriteErrorMessage(error).tr);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(Playlist playlist) async {
    if (_busyIds.contains(playlist.id)) return;
    final remove = _addedIds.contains(playlist.id);
    setState(() {
      _busyIds.add(playlist.id);
      _error = null;
    });
    try {
      final provider = context.read<AppProvider>();
      if (remove) {
        final items = await provider.getPlaylistItems(playlist.id);
        for (final item
            in items.where((item) => item.itemId == widget.itemId)) {
          await provider.removePlaylistItem(item.id, playlist.id);
        }
      } else {
        final ids = await provider.getPlaylistItemIds(playlist.id);
        if (!ids.contains(widget.itemId)) {
          await provider.addPlaylistItem(PlaylistItem(
            id: const Uuid().v4(),
            playlistId: playlist.id,
            itemId: widget.itemId,
            addedAt: DateTime.now(),
          ));
        }
      }
      final ids = await provider.getPlaylistItemIds(playlist.id);
      if (!mounted) return;
      setState(() {
        ids.contains(widget.itemId)
            ? _addedIds.add(playlist.id)
            : _addedIds.remove(playlist.id);
        _memberIds[playlist.id] = ids;
        final index = _playlists.indexWhere((p) => p.id == playlist.id);
        _playlists[index] = _playlists[index].copyWith(itemCount: ids.length);
      });
    } catch (error) {
      if (mounted) setState(() => _error = databaseWriteErrorMessage(error).tr);
    } finally {
      if (mounted) setState(() => _busyIds.remove(playlist.id));
    }
  }

  Widget _buildCover(Playlist playlist, Widget fallback) {
    final custom = playlist.coverPath;
    final paths = custom != null && custom.trim().isNotEmpty
        ? [custom]
        : (_memberIds[playlist.id] ?? [])
            .map((id) => _workCovers[id])
            .whereType<String>()
            .take(4)
            .toList();
    Widget image(String? path) => FadeInLocalImage(
        path: path,
        fit: BoxFit.cover,
        placeholder: fallback,
        errorWidget: fallback);
    Widget row(List<String> paths) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: image(paths.first)),
            if (paths.length > 1) ...[
              const SizedBox(width: 2),
              Expanded(child: image(paths[1])),
            ],
          ],
        );
    final wall = paths.length < 2
        ? image(paths.firstOrNull)
        : paths.length == 2
            ? row(paths)
            : Column(children: [
                Expanded(child: row(paths.take(2).toList())),
                const SizedBox(height: 2),
                Expanded(child: row(paths.skip(2).toList())),
              ]);
    return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(width: 64, height: 64, child: wall));
  }

  Widget _buildPlaylistRow(Playlist playlist) {
    final colors = Theme.of(context).colorScheme;
    final added = _addedIds.contains(playlist.id);
    final busy = _busyIds.contains(playlist.id);
    final fallback = ColoredBox(
      color: colors.primary.withValues(alpha: 0.08),
      child: Center(
          child: Icon(Icons.video_library_outlined,
              size: 22, color: colors.primary.withValues(alpha: 0.6))),
    );
    return Semantics(
      button: true,
      enabled: !busy,
      child: InkWell(
        onTap: busy ? null : () => Navigator.pop(context, playlist),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            _buildCover(playlist, fallback),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(playlist.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface)),
                    const SizedBox(height: 5),
                    Text(
                        '${playlist.typeLabel.tr} · ${'{n} 个条目'.trf({
                              'n': playlist.itemCount
                            })}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11, color: colors.onSurfaceVariant)),
                  ]),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 64,
              child: TextButton(
                key: ValueKey('membership-${playlist.id}'),
                onPressed: busy ? null : () => _toggle(playlist),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  foregroundColor:
                      added ? colors.onSurfaceVariant : colors.primary,
                  backgroundColor: added
                      ? colors.surfaceContainerHigh
                      : colors.primary.withValues(alpha: 0.1),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: busy
                      ? const SizedBox(
                          key: ValueKey('busy'),
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Column(
                          key: ValueKey(added),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                              Icon(
                                  added
                                      ? Icons.check_rounded
                                      : Icons.add_rounded,
                                  size: 18),
                              Text((added ? '取消添加' : '添加').tr,
                                  style: const TextStyle(fontSize: 11)),
                            ]),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final keyword = _search.text.trim().toLowerCase();
    final visible = _playlists
        .where((p) => p.name.toLowerCase().contains(keyword))
        .toList();
    final panelColor = colors.surfaceContainerHighest.withValues(alpha: 0.45);
    return AnimatedPadding(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.65,
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 4),
                width: 28,
                height: 3,
                decoration: BoxDecoration(
                    color: colors.onSurface.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(1.5)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
                child: Row(children: [
                  Expanded(
                      child: Text('添加到片单'.tr,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface))),
                  IconButton(
                      tooltip: '关闭'.tr,
                      icon: const Icon(Icons.close_rounded, size: 20),
                      color: colors.onSurfaceVariant,
                      onPressed: () => Navigator.pop(context)),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(fontSize: 14, color: colors.onSurface),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: '搜索片单名称'.tr,
                    hintStyle:
                        TextStyle(fontSize: 14, color: colors.onSurfaceVariant),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '清除'.tr,
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => setState(_search.clear)),
                    filled: true,
                    fillColor: panelColor,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 13),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                            color: colors.primary.withValues(alpha: 0.35))),
                  ),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
                  child: Row(children: [
                    Expanded(
                        child: Text(_error!,
                            style:
                                TextStyle(fontSize: 12, color: colors.error))),
                    if (_playlists.isEmpty)
                      TextButton(onPressed: _load, child: Text('重试'.tr)),
                  ]),
                ),
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : visible.isEmpty
                        ? Center(
                            child: SingleChildScrollView(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                      keyword.isEmpty
                                          ? Icons.video_library_outlined
                                          : Icons.search_off_rounded,
                                      size: 36,
                                      color: colors.onSurface
                                          .withValues(alpha: 0.25)),
                                  const SizedBox(height: 12),
                                  Text(
                                      (_playlists.isEmpty
                                              ? '暂无可添加的片单'
                                              : '没有匹配的片单')
                                          .tr,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                          fontSize: 14,
                                          color: colors.onSurfaceVariant)),
                                ]),
                          ))
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            itemCount: visible.length,
                            itemBuilder: (_, index) => Material(
                              color: panelColor,
                              borderRadius: BorderRadius.vertical(
                                  top: index == 0
                                      ? const Radius.circular(14)
                                      : Radius.zero,
                                  bottom: index == visible.length - 1
                                      ? const Radius.circular(14)
                                      : Radius.zero),
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _buildPlaylistRow(visible[index]),
                                    if (index != visible.length - 1)
                                      Divider(
                                          height: 0.5,
                                          thickness: 0.5,
                                          indent: 66,
                                          color: colors.outlineVariant
                                              .withValues(alpha: 0.3)),
                                  ]),
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
