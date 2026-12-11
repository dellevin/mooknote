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

  @override
  void initState() {
    super.initState();
    _loadAllItemIds();
    _loadCloudWorks();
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
                icon: const Icon(Icons.more_vert, size: 22),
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
                size: 36, color: colors.onSurface.withValues(alpha: 0.25)),
          ),
          const SizedBox(height: 16),
          Text('还没有片单'.tr,
              style: TextStyle(
                  fontSize: 15,
                  color: colors.onSurface.withValues(alpha: 0.4))),
          const SizedBox(height: 6),
          Text('点击右上角 + 创建一个片单吧'.tr,
              style: TextStyle(
                  fontSize: 12,
                  color: colors.onSurface.withValues(alpha: 0.3))),
        ],
      ),
    );
  }

  // ─── 列表视图（长按1秒拖动排序 + 左滑操作）──────────────────────────

  Widget _buildListView(
      BuildContext context, List<Playlist> playlists, AppProvider provider) {
    return ReorderableListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
    final typeColor = _typeColor(playlist.type, colors);
    final covers = _getCoverPaths(playlist, provider);
    const actionWidth = 56.0;

    return Padding(
      key: Key(playlist.id),
      padding: const EdgeInsets.only(bottom: 12),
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
                  final target = offset < -actionWidth ? -actionWidth * 2 : 0.0;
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
                        builder: (_) => PlaylistDetailPage(playlist: playlist)),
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
                    padding: const EdgeInsets.all(14),
                    decoration: _cardDecoration(colors),
                    child: Row(
                      children: [
                        _buildCoverWall(context, playlist, covers, typeColor),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(playlist.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                            color: colors.onSurface)),
                                  ),
                                  const SizedBox(width: 8),
                                  _buildTypeTag(playlist.typeLabel, typeColor),
                                ],
                              ),
                              if (playlist.description.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(playlist.description,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: colors.onSurface
                                            .withValues(alpha: 0.4))),
                              ],
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Icon(Icons.collections_outlined,
                                      size: 13,
                                      color: colors.onSurface
                                          .withValues(alpha: 0.3)),
                                  const SizedBox(width: 4),
                                  Text('{n} 个条目'.trf({'n': playlist.itemCount}),
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: colors.onSurface
                                              .withValues(alpha: 0.3))),
                                  const Spacer(),
                                  Text(_formatDate(playlist.updatedAt),
                                      style: TextStyle(
                                          fontSize: 10,
                                          color: colors.onSurface
                                              .withValues(alpha: 0.25))),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── 网格视图 ──────────────────────────────────────────────────────

  Widget _buildGridView(
      BuildContext context, List<Playlist> playlists, AppProvider provider) {
    final colors = Theme.of(context).colorScheme;
    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      physics: const AlwaysScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 0.62,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: playlists.length,
      itemBuilder: (context, index) {
        final playlist = playlists[index];
        final typeColor = _typeColor(playlist.type, colors);
        final covers = _getCoverPaths(playlist, provider, limit: 4);

        return GestureDetector(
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
          child: Container(
            decoration: _cardDecoration(colors, radius: 12),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child:
                      _buildGridCoverWall(context, playlist, covers, typeColor),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(playlist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface)),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          _buildTypeTag(playlist.typeLabel, typeColor,
                              compact: true),
                          const Spacer(),
                          Icon(Icons.collections_outlined,
                              size: 10,
                              color: colors.onSurface.withValues(alpha: 0.3)),
                          const SizedBox(width: 2),
                          Text('${playlist.itemCount}',
                              style: TextStyle(
                                  fontSize: 10,
                                  color: colors.onSurface
                                      .withValues(alpha: 0.35))),
                        ],
                      ),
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

  /// 卡片装饰 — 背景接近页面底色，靠清晰描边 + 轻投影做出分隔
  BoxDecoration _cardDecoration(ColorScheme colors, {double radius = 14}) {
    return BoxDecoration(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: colors.outlineVariant, width: 0.8),
      boxShadow: [
        BoxShadow(
          color: colors.shadow.withValues(alpha: 0.06),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  Widget _buildTypeTag(String label, Color color, {bool compact = false}) {
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: compact ? 4 : 6, vertical: compact ? 1 : 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(compact ? 3 : 4),
      ),
      child: Text(label.tr,
          style: TextStyle(
            fontSize: compact ? 9 : 10,
            fontWeight: FontWeight.w500,
            color: color,
          )),
    );
  }

  Color _typeColor(String type, ColorScheme colors) {
    return switch (type) {
      'movie' => Colors.blue,
      'book' => Colors.teal,
      'game' => Colors.orange,
      'all' => Colors.purple,
      _ => colors.onSurface,
    };
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inDays == 0) return '今天'.tr;
    if (diff.inDays == 1) return '昨天'.tr;
    if (diff.inDays < 7) return '{n}天前'.trf({'n': diff.inDays});
    return '${dt.month}/${dt.day}';
  }

  Widget _buildGridCoverWall(BuildContext context, Playlist playlist,
      List<String?> covers, Color typeColor) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final typeIcon = switch (playlist.type) {
      'movie' => Icons.movie_outlined,
      'book' => Icons.menu_book_outlined,
      'game' => Icons.sports_esports_outlined,
      'all' => Icons.all_inclusive,
      _ => Icons.list_outlined,
    };
    final valid =
        covers.whereType<String>().where((p) => p.isNotEmpty).toList();

    // 空片单：类型色渐变 + 大图标（与新增页预览卡回退样式一致）
    if (valid.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              typeColor.withValues(alpha: isDark ? 0.22 : 0.10),
              typeColor.withValues(alpha: isDark ? 0.40 : 0.24),
            ],
          ),
        ),
        child: Center(
            child: Icon(typeIcon,
                size: 36,
                color: typeColor.withValues(alpha: isDark ? 0.7 : 0.5))),
      );
    }

    // 拼贴封面墙：1张铺满 / 2张左右 / 3张上二下一 / ≥4张四角2×2
    final count = valid.length;
    const hGap = SizedBox(width: 2);
    const vGap = SizedBox(height: 2);

    // 显式 ClipRRect 硬裁剪：横图也严格切在各自格子内，不依赖父级隐式裁剪
    Widget cell(String path) => Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: FadeInLocalImage(
              path: path,
              fit: BoxFit.cover,
              errorWidget: Container(
                color: colors.surfaceContainerHighest,
                child: Icon(typeIcon,
                    size: 18, color: colors.onSurface.withValues(alpha: 0.2)),
              ),
            ),
          ),
        );

    // stretch：让单元格拿到紧高度约束，横图才能填满格子后由 cover 裁切，
    // 否则 Image 在松高度下按自身比例收缩，横图上下会留大片白
    Widget row2(List<String> paths) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            cell(paths[0]),
            hGap,
            cell(paths[1]),
          ],
        );

    if (count == 1) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: FadeInLocalImage(path: valid.first, fit: BoxFit.cover),
      );
    }
    if (count == 2) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [cell(valid[0]), hGap, cell(valid[1])],
      );
    }
    if (count == 3) {
      return Column(
        children: [
          Expanded(child: row2(valid.sublist(0, 2))),
          vGap,
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                cell(valid[2]),
                hGap,
                const Expanded(child: SizedBox.shrink()),
              ],
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        Expanded(child: row2(valid.sublist(0, 2))),
        vGap,
        Expanded(child: row2(valid.sublist(2, 4))),
      ],
    );
  }

  Widget _buildCoverWall(BuildContext context, Playlist playlist,
      List<String?> covers, Color typeColor) {
    final typeIcon = switch (playlist.type) {
      'movie' => Icons.movie_outlined,
      'book' => Icons.menu_book_outlined,
      'game' => Icons.sports_esports_outlined,
      'all' => Icons.all_inclusive,
      _ => Icons.list_outlined,
    };

    if (covers.isEmpty) {
      return Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          color: typeColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(typeIcon, size: 28, color: typeColor),
      );
    }

    final valid =
        covers.whereType<String>().where((p) => p.isNotEmpty).toList();
    if (valid.isEmpty) {
      return Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          color: typeColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(typeIcon, size: 28, color: typeColor),
      );
    }

    const wallSize = 64.0;
    const gap = 2.0;

    Widget cell(String path) => Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: FadeInLocalImage(
              path: path,
              fit: BoxFit.cover,
              errorWidget: Container(
                color: typeColor.withValues(alpha: 0.08),
                child: Icon(typeIcon,
                    size: 14, color: typeColor.withValues(alpha: 0.3)),
              ),
            ),
          ),
        );

    // stretch：横图单元格也拿紧高度，填满后由 cover 裁切，避免上下留白
    Widget row2(List<String> paths) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            cell(paths[0]),
            const SizedBox(width: gap),
            cell(paths[1])
          ],
        );

    Widget wall;
    final count = valid.length;
    if (count == 1) {
      wall = FadeInLocalImage(path: valid.first, fit: BoxFit.cover);
    } else if (count == 2) {
      wall = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [cell(valid[0]), const SizedBox(width: gap), cell(valid[1])],
      );
    } else if (count == 3) {
      wall = Column(
        children: [
          Expanded(child: row2(valid.sublist(0, 2))),
          const SizedBox(height: gap),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                cell(valid[2]),
                const SizedBox(width: gap),
                const Expanded(child: SizedBox.shrink()),
              ],
            ),
          ),
        ],
      );
    } else {
      wall = Column(
        children: [
          Expanded(child: row2(valid.sublist(0, 2))),
          const SizedBox(height: gap),
          Expanded(child: row2(valid.sublist(2, 4))),
        ],
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(width: wallSize, height: wallSize, child: wall),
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
    final typeColor = _typeColor(playlist.type, colors);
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
                  Row(
                    children: [
                      _buildTypeTag(playlist.typeLabel, typeColor,
                          compact: true),
                      const SizedBox(width: 8),
                      Icon(Icons.collections_outlined,
                          size: 11,
                          color: colors.onSurface.withValues(alpha: 0.3)),
                      const SizedBox(width: 3),
                      Text('{n} 个条目'.trf({'n': playlist.itemCount}),
                          style: TextStyle(
                              fontSize: 11,
                              color: colors.onSurface.withValues(alpha: 0.35))),
                    ],
                  ),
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
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
