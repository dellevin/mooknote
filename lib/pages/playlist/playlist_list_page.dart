import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../models/data_models.dart';
import '../../utils/database_error_helper.dart';
import '../../utils/toast_util.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/fade_in_local_image.dart';
import 'playlist_create_page.dart';
import 'playlist_detail_page.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_overlay.dart';
import '../../l10n/app_strings.dart';

class PlaylistListPage extends StatefulWidget {
  const PlaylistListPage({super.key});

  @override
  State<PlaylistListPage> createState() => _PlaylistListPageState();
}

class _PlaylistListPageState extends State<PlaylistListPage> {
  final Map<String, List<String>> _playlistItemIds = {};
  int _layoutStyle = UserPrefs().playlistLayoutStyle;
  final Map<String, double> _slideOffsets = {};
  // 云模式内存只有首页分片，封面解析需要全量作品列表兜底
  List<Movie> _cloudMovies = const [];
  List<Book> _cloudBooks = const [];
  List<Game> _cloudGames = const [];
  double _dragStartX = 0;
  double _dragStartOffset = 0;
  bool _isHorizontalDrag = false;
  // 拖拽排序期间冻结列表，避免 provider 通知导致 itemCount 变化触发框架崩溃
  List<Playlist>? _frozenPlaylists;
  MediaDataLease? _mediaLease;

  @override
  void initState() {
    super.initState();
    _loadLocalMedia();
    _loadAllItemIds();
    _loadCloudWorks();
  }

  Future<void> _loadLocalMedia() async {
    final provider = context.read<AppProvider>();
    final domains = provider.localPlaylistMediaDomains('all');
    if (domains.isEmpty) return;
    try {
      final lease = await provider.acquireMediaData(domains);
      if (!mounted) {
        lease.release();
        return;
      }
      _mediaLease = lease;
    } catch (e) {
      debugPrint('[PlaylistList] 加载媒体数据失败: $e');
    }
  }

  @override
  void dispose() {
    _mediaLease?.release();
    super.dispose();
  }

  Future<void> _loadCloudWorks() async {
    final provider = context.read<AppProvider>();
    final prefs = UserPrefs();
    if (prefs.cloudMovieMode) {
      _cloudMovies = await provider.cloudAllMovies();
    }
    if (prefs.cloudBookMode) {
      _cloudBooks = await provider.cloudAllBooks();
    }
    if (prefs.cloudGameMode) {
      _cloudGames = await provider.cloudAllGames();
    }
    if (mounted) setState(() {});
  }

  /// 下拉刷新：片单、条目 id、封面兜底作品全部重拉
  Future<void> _refresh() async {
    final provider = context.read<AppProvider>();
    await provider.refreshPlaylists();
    if (!mounted) return;
    _playlistItemIds.clear();
    await Future.wait([_loadAllItemIds(), _loadCloudWorks()]);
  }

  Future<void> _loadAllItemIds() async {
    final provider = context.read<AppProvider>();
    for (final playlist in provider.playlists) {
      final ids = await provider.getPlaylistItemIds(playlist.id);
      if (!mounted) return;
      setState(() {
        _playlistItemIds[playlist.id] = ids;
      });
    }
  }

  List<String?> _getCoverPaths(Playlist playlist, AppProvider provider,
      {int limit = 4}) {
    final prefs = UserPrefs();
    final movies = prefs.cloudMovieMode ? _cloudMovies : provider.movies;
    final books = prefs.cloudBookMode ? _cloudBooks : provider.books;
    final games = prefs.cloudGameMode ? _cloudGames : provider.games;
    final ids = _playlistItemIds[playlist.id] ?? [];
    final covers = <String?>[];
    for (final id in ids.take(limit)) {
      if (playlist.type == 'movie') {
        final movie = movies.where((m) => m.id == id).firstOrNull;
        covers.add(movie?.posterPath);
      } else if (playlist.type == 'book') {
        final book = books.where((b) => b.id == id).firstOrNull;
        covers.add(book?.coverPath);
      } else if (playlist.type == 'game') {
        final game = games.where((g) => g.id == id).firstOrNull;
        covers.add(game?.coverPath);
      } else {
        // 所有类型：依次在影视/书籍/游戏中查找
        final movie = movies.where((m) => m.id == id).firstOrNull;
        if (movie != null) {
          covers.add(movie.posterPath);
          continue;
        }
        final book = books.where((b) => b.id == id).firstOrNull;
        if (book != null) {
          covers.add(book.coverPath);
          continue;
        }
        final game = games.where((g) => g.id == id).firstOrNull;
        covers.add(game?.coverPath);
      }
    }
    return covers;
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, provider, _) {
        final playlists = _frozenPlaylists ?? provider.playlists;

        return Scaffold(
          appBar: AppBar(
            leading: const AppBackButton(),
            title: Text('书影片单'.tr),
            actions: [
              IconButton(
                icon: const Icon(Icons.add, size: 22),
                tooltip: '创建片单'.tr,
                onPressed: () async {
                  final result = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const PlaylistCreatePage()),
                  );
                  if (result == true && mounted) {
                    provider.loadPlaylists();
                    _loadAllItemIds();
                  }
                },
              ),
              IconButton(
                icon: Icon(
                    _layoutStyle == 0
                        ? Icons.view_list_outlined
                        : Icons.grid_view_outlined,
                    size: 22),
                tooltip: '显示方式'.tr,
                onPressed: _showLayoutSheet,
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: _refresh,
            child: playlists.isEmpty
                ? _buildEmptyScrollable(context)
                : _layoutStyle == 0
                    ? _buildListView(context, playlists, provider)
                    : _buildGridView(context, playlists, provider),
          ),
        );
      },
    );
  }

  /// 空态也要可滚动，下拉刷新才能在没有片单时触发
  Widget _buildEmptyScrollable(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: _buildEmpty(context),
        ),
      ),
    );
  }

  Widget _buildEmpty(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(18)),
            child: Icon(Icons.playlist_play,
                size: 36, color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Text('还没有片单'.tr,
              style: TextStyle(fontSize: 15, color: colors.onSurfaceVariant)),
          const SizedBox(height: 6),
          Text('点击右上角 + 创建一个片单吧'.tr,
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
        ],
      ),
    );
  }

  // ─── 列表视图（长按1秒拖动排序 + 左滑操作）──────────────────────────

  Widget _buildListView(
      BuildContext context, List<Playlist> playlists, AppProvider provider) {
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: playlists.length,
      onReorderStart: (_) => _frozenPlaylists = List.of(playlists),
      onReorderEnd: (_) {
        if (mounted) setState(() => _frozenPlaylists = null);
      },
      onReorder: (oldIndex, newIndex) async {
        if (newIndex > oldIndex) newIndex--;
        final list = List<Playlist>.from(playlists);
        final item = list.removeAt(oldIndex);
        list.insert(newIndex, item);
        try {
          await provider.reorderPlaylists(list.map((p) => p.id).toList());
        } catch (error) {
          if (context.mounted) {
            ToastUtil.show(
              context,
              databaseWriteErrorMessage(error).tr,
            );
          }
        }
      },
      proxyDecorator: (child, index, animation) {
        return AnimatedBuilder(
          animation: animation,
          builder: (_, __) {
            final t = Curves.easeInOut.transform(animation.value);
            return Transform.scale(
              scale: 1.0 + 0.03 * t,
              child: Opacity(opacity: 1.0 - 0.15 * t, child: child),
            );
          },
        );
      },
      itemBuilder: (context, index) {
        final playlist = playlists[index];
        return _buildSlidableCard(context, playlist, index, provider);
      },
    );
  }

  /// 左滑露出的圆形操作按钮（实心 + 白图标，与详情页悬浮按钮同风格）
  Widget _buildSlideAction({
    required IconData icon,
    required Color color,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.3),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, size: 18, color: iconColor),
      ),
    );
  }

  Widget _buildSlidableCard(BuildContext context, Playlist playlist, int index,
      AppProvider provider) {
    final colors = Theme.of(context).colorScheme;
    final covers = _getCoverPaths(playlist, provider);
    const actionWidth = 56.0;

    return Padding(
      key: Key(playlist.id),
      padding: const EdgeInsets.only(bottom: 10),
      child: TapRegion(
        onTapOutside: (_) {
          if ((_slideOffsets[playlist.id] ?? 0) != 0) {
            setState(() => _slideOffsets[playlist.id] = 0.0);
          }
        },
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            // 底层：操作按钮
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              child: Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Row(
                    children: [
                      _buildSlideAction(
                        icon: Icons.edit_outlined,
                        color: colors.primary,
                        iconColor: colors.onPrimary,
                        onTap: () async {
                          setState(() => _slideOffsets[playlist.id] = 0.0);
                          final result = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    PlaylistCreatePage(playlist: playlist)),
                          );
                          if (result == true && mounted) {
                            provider.loadPlaylists();
                            _loadAllItemIds();
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      _buildSlideAction(
                        icon: Icons.delete_outline,
                        color: colors.error,
                        iconColor: colors.onError,
                        onTap: () async {
                          setState(() => _slideOffsets[playlist.id] = 0.0);
                          await _showDeleteDialog(context, playlist, provider);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // 上层：卡片内容（左滑 + 长按1秒拖动排序）
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOut,
              transform: Matrix4.translationValues(
                  _slideOffsets[playlist.id] ?? 0, 0, 0),
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (event) {
                  _dragStartX = event.position.dx;
                  _dragStartOffset = _slideOffsets[playlist.id] ?? 0;
                  _isHorizontalDrag = false;
                },
                onPointerMove: (event) {
                  final dx = event.position.dx - _dragStartX;
                  if (!_isHorizontalDrag && dx.abs() > 10) {
                    if (dx < 0 || _dragStartOffset < 0) {
                      _isHorizontalDrag = true;
                    }
                  }
                  if (_isHorizontalDrag) {
                    setState(() {
                      _slideOffsets[playlist.id] =
                          (_dragStartOffset + dx).clamp(-actionWidth * 2, 0.0);
                    });
                  }
                },
                onPointerUp: (_) {
                  if (_isHorizontalDrag) {
                    final offset = _slideOffsets[playlist.id] ?? 0.0;
                    final target =
                        offset < -actionWidth ? -actionWidth * 2 : 0.0;
                    setState(() => _slideOffsets[playlist.id] = target);
                  }
                  _isHorizontalDrag = false;
                },
                child: GestureDetector(
                  onTap: () async {
                    if ((_slideOffsets[playlist.id] ?? 0) < 0) {
                      setState(() => _slideOffsets[playlist.id] = 0.0);
                      return;
                    }
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              PlaylistDetailPage(playlist: playlist)),
                    );
                    if (mounted) {
                      provider.loadPlaylists();
                      _loadAllItemIds();
                    }
                  },
                  // 长按1秒后可拖动排序
                  child: ReorderableDelayedDragStartListener(
                    index: index,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: _cardDecoration(colors),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox(
                              width: 72,
                              height: 80,
                              child: _buildCoverWall(context, playlist, covers),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(playlist.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: colors.onSurface)),
                                if (playlist.description.isNotEmpty) ...[
                                  const SizedBox(height: 5),
                                  Text(playlist.description,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: colors.onSurfaceVariant)),
                                ],
                                const SizedBox(height: 8),
                                _buildMetadata(playlist, colors),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(Icons.chevron_right_rounded,
                              size: 18, color: colors.onSurfaceVariant),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── 网格视图 ──────────────────────────────────────────────────────

  Widget _buildGridView(
      BuildContext context, List<Playlist> playlists, AppProvider provider) {
    final colors = Theme.of(context).colorScheme;
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      physics: const AlwaysScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 240,
        mainAxisExtent:
            240 + (MediaQuery.textScalerOf(context).scale(14) - 14) * 3,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: playlists.length,
      itemBuilder: (context, index) {
        final playlist = playlists[index];
        final covers = _getCoverPaths(playlist, provider, limit: 4);

        return Material(
          color: colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: colors.outlineVariant, width: 0.6),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => PlaylistDetailPage(playlist: playlist)),
              );
              if (mounted) {
                provider.loadPlaylists();
                _loadAllItemIds();
              }
            },
            onLongPress: () => _showActionSheet(context, playlist, provider),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _buildCoverWall(context, playlist, covers),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: MediaQuery.textScalerOf(context).scale(14) *
                            1.3 *
                            2,
                        child: Text(playlist.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 14,
                                height: 1.3,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface)),
                      ),
                      const SizedBox(height: 6),
                      _buildMetadata(playlist, colors),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ─── 通用组件 ──────────────────────────────────────────────────────

  BoxDecoration _cardDecoration(ColorScheme colors) {
    return BoxDecoration(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: colors.outlineVariant, width: 0.6),
    );
  }

  Widget _buildMetadata(Playlist playlist, ColorScheme colors) {
    return Text(
      '${playlist.typeLabel.tr} · ${'{n} 个条目'.trf({'n': playlist.itemCount})}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
    );
  }

  /// 两种布局共用封面：三张时左一右二，避免四宫格缺角。
  Widget _buildCoverWall(
      BuildContext context, Playlist playlist, List<String?> covers) {
    final colors = Theme.of(context).colorScheme;
    final typeIcon = switch (playlist.type) {
      'movie' => Icons.movie_outlined,
      'book' => Icons.menu_book_outlined,
      'game' => Icons.sports_esports_outlined,
      _ => Icons.collections_bookmark_outlined,
    };
    final valid =
        covers.whereType<String>().where((p) => p.isNotEmpty).take(4).toList();

    Widget placeholder() => ColoredBox(
          color: colors.surfaceContainerHighest,
          child: Center(
            child: Icon(typeIcon, size: 28, color: colors.onSurfaceVariant),
          ),
        );

    Widget image(String path) => ClipRect(
          child: FadeInLocalImage(
            path: path,
            fit: BoxFit.cover,
            placeholder: placeholder(),
            errorWidget: placeholder(),
          ),
        );

    if (valid.isEmpty) return placeholder();
    if (valid.length == 1) return image(valid.first);

    Widget column(List<String> paths) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: image(paths.first)),
            if (paths.length > 1) ...[
              const SizedBox(height: 2),
              Expanded(child: image(paths.last)),
            ],
          ],
        );

    final split = valid.length == 4 ? 2 : 1;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: column(valid.sublist(0, split))),
        const SizedBox(width: 2),
        Expanded(child: column(valid.sublist(split))),
      ],
    );
  }

  // ─── 操作菜单 ──────────────────────────────────────────────────────

  /// 显示方式选择弹层：列表视图 / 网格视图
  void _showLayoutSheet() {
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: Container(
                  width: 28,
                  height: 3,
                  decoration: BoxDecoration(
                    color: colors.onSurface.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Text(
                '显示方式'.tr,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface),
              ),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(14),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _buildLayoutOption(
                    ctx,
                    icon: Icons.view_list_rounded,
                    label: '列表视图'.tr,
                    value: 0,
                    colors: colors,
                  ),
                  Divider(
                      height: 0.5,
                      thickness: 0.5,
                      indent: 56,
                      color: colors.outlineVariant.withValues(alpha: 0.3)),
                  _buildLayoutOption(
                    ctx,
                    icon: Icons.grid_view_rounded,
                    label: '网格视图'.tr,
                    value: 1,
                    colors: colors,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLayoutOption(
    BuildContext ctx, {
    required IconData icon,
    required String label,
    required int value,
    required ColorScheme colors,
  }) {
    final selected = _layoutStyle == value;
    return InkWell(
      onTap: () {
        Navigator.pop(ctx);
        if (_layoutStyle == value) return;
        setState(() => _layoutStyle = value);
        UserPrefs().setPlaylistLayoutStyle(value);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 17, color: colors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: colors.onSurface,
                ),
              ),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 19, color: colors.primary),
          ],
        ),
      ),
    );
  }

  void _showActionSheet(
      BuildContext context, Playlist playlist, AppProvider provider) {
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: Container(
                  width: 28,
                  height: 3,
                  decoration: BoxDecoration(
                    color: colors.onSurface.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
              ),
            ),
            // 片单信息头
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(playlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface)),
                  const SizedBox(height: 8),
                  _buildMetadata(playlist, colors),
                ],
              ),
            ),
            // 操作组
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(14),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _buildSheetAction(
                    icon: Icons.edit_outlined,
                    label: '编辑片单'.tr,
                    color: colors.primary,
                    onTap: () async {
                      Navigator.pop(ctx);
                      final result = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                            builder: (_) =>
                                PlaylistCreatePage(playlist: playlist)),
                      );
                      if (result == true && mounted) {
                        provider.loadPlaylists();
                        _loadAllItemIds();
                      }
                    },
                  ),
                  Divider(
                      height: 0.5,
                      thickness: 0.5,
                      indent: 56,
                      color: colors.outlineVariant.withValues(alpha: 0.3)),
                  _buildSheetAction(
                    icon: Icons.delete_outline,
                    label: '删除片单'.tr,
                    color: colors.error,
                    onTap: () async {
                      Navigator.pop(ctx);
                      final confirmed =
                          await _showDeleteDialog(context, playlist, provider);
                      if (confirmed == true && mounted) {
                        provider.loadPlaylists();
                        _loadAllItemIds();
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Widget _buildSheetAction({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
                child:
                    Text(label, style: TextStyle(fontSize: 14, color: color))),
          ],
        ),
      ),
    );
  }

  Future<bool?> _showDeleteDialog(
      BuildContext context, Playlist playlist, AppProvider provider) {
    final colors = Theme.of(context).colorScheme;
    return appDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('确认删除'.tr,
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.onSurface)),
        content: Text('确定要删除片单「{name}」吗？'.trf({'name': playlist.name}),
            style: TextStyle(
                fontSize: 14,
                color: colors.onSurface.withValues(alpha: 0.6),
                height: 1.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('取消'.tr,
                style:
                    TextStyle(color: colors.onSurface.withValues(alpha: 0.6))),
          ),
          ElevatedButton(
            onPressed: () async {
              await provider.removePlaylist(playlist.id);
              if (!ctx.mounted) return;
              Navigator.pop(ctx, true);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            ),
            child: Text('删除'.tr),
          ),
        ],
        actionsPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }
}
