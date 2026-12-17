import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../providers/app_provider.dart';
import '../../models/data_models.dart';
import '../../l10n/app_strings.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/animated_star_rating.dart';
import '../../utils/database_error_helper.dart';
import '../../utils/toast_util.dart';
import '../../utils/user_prefs.dart';

class PlaylistAddItemPage extends StatefulWidget {
  final Playlist playlist;
  const PlaylistAddItemPage({super.key, required this.playlist});

  @override
  State<PlaylistAddItemPage> createState() => _PlaylistAddItemPageState();
}

class _PlaylistAddItemPageState extends State<PlaylistAddItemPage> {
  final _searchController = TextEditingController();
  List<String> _existingItemIds = [];
  // 正在添加/移除的条目，防止 await 期间连点造成重复插入
  final Set<String> _busyItemIds = {};
  String _keyword = '';
  final Set<String> _selectedItemIds = {};
  bool _batchMode = false;
  bool _batchAdding = false;
  bool _loading = true;
  // 云模式内存只有首页分片，候选列表需要全量作品
  List<Movie> _cloudMovies = const [];
  List<Book> _cloudBooks = const [];
  List<Game> _cloudGames = const [];

  @override
  void initState() {
    super.initState();
    _loadExisting();
    _loadCloudWorks();
  }

  Future<void> _loadCloudWorks() async {
    final provider = context.read<AppProvider>();
    final prefs = UserPrefs();
    final type = widget.playlist.type;
    if (prefs.cloudMovieMode && (type == 'movie' || type == 'all')) {
      _cloudMovies = await provider.cloudAllMovies();
    }
    if (prefs.cloudBookMode && (type == 'book' || type == 'all')) {
      _cloudBooks = await provider.cloudAllBooks();
    }
    if (prefs.cloudGameMode && (type == 'game' || type == 'all')) {
      _cloudGames = await provider.cloudAllGames();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadExisting() async {
    final provider = context.read<AppProvider>();
    final ids = await provider.getPlaylistItemIds(widget.playlist.id);
    if (!mounted) return;
    setState(() {
      _existingItemIds = ids;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final provider = context.watch<AppProvider>();
    final type = widget.playlist.type;

    // 获取对应类型的条目列表（云模式用全量作品，避免首页分片漏掉条目）
    final prefs = UserPrefs();
    final movies = prefs.cloudMovieMode ? _cloudMovies : provider.movies;
    final books = prefs.cloudBookMode ? _cloudBooks : provider.books;
    final games = prefs.cloudGameMode ? _cloudGames : provider.games;
    List<_SelectableItem> items;
    if (type == 'movie' || type == 'all') {
      items = movies
          .where((m) => !m.isDeleted)
          .map((m) => _SelectableItem(
                id: m.id,
                title: m.title,
                coverPath: m.posterPath,
                rating: m.rating,
                subtitle: m.directors.isNotEmpty
                    ? m.directors.take(2).join(' / ')
                    : '',
                type: 'movie',
                tags: m.genres,
                searchValues: [...m.alternateTitles, ...m.directors, ...m.writers, ...m.actors],
              ))
          .toList();
    } else {
      items = [];
    }
    if (type == 'book' || type == 'all') {
      items.addAll(books.where((b) => !b.isDeleted).map((b) => _SelectableItem(
            id: b.id,
            title: b.title,
            coverPath: b.coverPath,
            rating: b.rating,
            subtitle: b.authors.isNotEmpty ? b.authors.take(2).join(' / ') : '',
            type: 'book',
            tags: b.genres,
            searchValues: [...b.alternateTitles, ...b.authors, ...b.translators, if (b.publisher != null) b.publisher!],
          )));
    }
    if (type == 'game' || type == 'all') {
      items.addAll(games.where((g) => !g.isDeleted).map((g) => _SelectableItem(
            id: g.id,
            title: g.title,
            coverPath: g.coverPath,
            rating: g.rating,
            subtitle:
                g.developer.isNotEmpty ? g.developer.take(2).join(' / ') : '',
            type: 'game',
            tags: g.genres,
            searchValues: [...g.developer, ...g.platforms],
          )));
    }

    // #标签可连续输入，也可用空格与普通关键词混合；多个标签取交集。
    final tagPattern = RegExp(r'#([^#\s]+)');
    final tags = tagPattern.allMatches(_keyword).map((m) => m.group(1)!.toLowerCase()).toSet();
    final keywords = _keyword.replaceAll(tagPattern, ' ').replaceAll('#', ' ')
        .trim().toLowerCase().split(RegExp(r'\s+')).where((k) => k.isNotEmpty).toList();
    items = items.where((item) {
      final text = [item.title, ...item.tags, ...item.searchValues].join('\n').toLowerCase();
      final itemTags = item.tags.map((t) => t.toLowerCase()).toSet();
      return keywords.every(text.contains) && tags.every(itemTags.contains);
    }).toList();
    final selectableIds = items.where((i) => !_existingItemIds.contains(i.id)).map((i) => i.id).toSet();

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(type == 'all'
            ? '添加条目'.tr
            : '添加{type}'.trf({'type': widget.playlist.typeLabel.tr})),
        actions: [
          TextButton(
            onPressed: _batchAdding || _loading || _busyItemIds.isNotEmpty ? null : () => setState(() {
              _batchMode = !_batchMode;
              _selectedItemIds.clear();
            }),
            child: Text((_batchMode ? '取消' : '批量添加').tr),
          ),
        ],
      ),
      bottomNavigationBar: _batchMode
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: _batchAdding || _selectedItemIds.isEmpty ? null : _addSelectedItems,
                  child: _batchAdding
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text('添加所选（{n}）'.trf({'n': _selectedItemIds.length})),
                ),
              ),
            )
          : null,
      body: Column(
        children: [
          // 搜索框
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _searchController,
              style: TextStyle(fontSize: 15, color: colors.onSurface),
              decoration: InputDecoration(
                hintText: '搜索名称、标签、作者、导演、演员…'.tr,
                helperText: '输入 #科幻#冒险 可组合筛选标签，也可混合关键词'.tr,
                helperMaxLines: 2,
                hintStyle: TextStyle(
                    color: colors.onSurface.withValues(alpha: 0.3),
                    fontSize: 15),
                prefixIcon: Icon(Icons.search,
                    color: colors.onSurface.withValues(alpha: 0.4), size: 22),
                suffixIcon: _searchController.text.isNotEmpty
                    ? GestureDetector(
                        onTap: () {
                          _searchController.clear();
                          setState(() => _keyword = '');
                        },
                        child: Container(
                          margin: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(Icons.close,
                              color: colors.onSurface.withValues(alpha: 0.5),
                              size: 16),
                        ),
                      )
                    : null,
                filled: true,
                fillColor: colors.surfaceContainerHighest,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: colors.primary, width: 1.5)),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
              onChanged: (v) => setState(() => _keyword = v),
            ),
          ),
          if (_batchMode)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(child: Text('已选 {n} 项'.trf({'n': _selectedItemIds.length}))),
                  TextButton(
                    onPressed: _batchAdding || selectableIds.isEmpty ? null : () => setState(() {
                      if (_selectedItemIds.containsAll(selectableIds)) {
                        _selectedItemIds.removeAll(selectableIds);
                      } else {
                        _selectedItemIds.addAll(selectableIds);
                      }
                    }),
                    child: Text((_selectedItemIds.containsAll(selectableIds) && selectableIds.isNotEmpty
                        ? '取消选择当前结果' : '全选当前结果').tr),
                  ),
                ],
              ),
            ),
          // 列表
          Expanded(
            child: _loading
                ? const Center(
                    child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2)))
                : items.isEmpty
                    ? Center(
                        child: Text(
                            type == 'all'
                                ? '没有找到条目'.tr
                                : '没有找到{type}'.trf(
                                    {'type': widget.playlist.typeLabel.tr}),
                            style: TextStyle(
                                fontSize: 14,
                                color:
                                    colors.onSurface.withValues(alpha: 0.3))),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 4),
                        itemCount: items.length,
                        itemBuilder: (context, index) =>
                            _buildItem(context, items[index], provider),
                      ),
          ),
        ],
      ),
    );
  }

  Future<void> _addSelectedItems() async {
    final provider = context.read<AppProvider>();
    final selected = Set<String>.from(_selectedItemIds);
    setState(() => _batchAdding = true);
    try {
      final existing = (await provider.getPlaylistItemIds(widget.playlist.id)).toSet();
      for (final id in selected) {
        if (!existing.contains(id)) {
          await provider.addPlaylistItem(PlaylistItem(
            id: const Uuid().v4(),
            playlistId: widget.playlist.id,
            itemId: id,
            addedAt: DateTime.now(),
          ));
          existing.add(id);
        }
        if (mounted) {
          setState(() {
            if (!_existingItemIds.contains(id)) _existingItemIds.add(id);
            _selectedItemIds.remove(id);
          });
        }
      }
      if (mounted) ToastUtil.show(context, '所选作品已添加'.tr);
    } catch (error) {
      // 已成功的项目保留，未成功的继续选中，便于重试且不会重复添加。
      if (mounted) ToastUtil.show(context, databaseWriteErrorMessage(error).tr);
    } finally {
      if (mounted) setState(() => _batchAdding = false);
    }
  }

  Widget _buildItem(
      BuildContext context, _SelectableItem item, AppProvider provider) {
    final colors = Theme.of(context).colorScheme;
    final isAdded = _existingItemIds.contains(item.id);
    final type = widget.playlist.type;

    return GestureDetector(
      onTap: () async {
        if (_batchAdding) return;
        if (_batchMode) {
          if (isAdded) return;
          setState(() {
            if (!_selectedItemIds.add(item.id)) _selectedItemIds.remove(item.id);
          });
          return;
        }
        // 防止快速连点：await 期间集合尚未更新，会重复插入/删除
        if (_busyItemIds.contains(item.id)) return;
        _busyItemIds.add(item.id);
        try {
          if (isAdded) {
            final playlistItems =
                await provider.getPlaylistItems(widget.playlist.id);
            PlaylistItem? match;
            for (final pi in playlistItems) {
              if (pi.itemId == item.id) {
                match = pi;
                break;
              }
            }
            // 条目可能已被同步或其他页面删除
            if (match == null) {
              if (mounted) setState(() => _existingItemIds.remove(item.id));
              return;
            }
            await provider.removePlaylistItem(match.id, widget.playlist.id);
            if (!mounted) return;
            setState(() {
              _existingItemIds.remove(item.id);
            });
          } else {
            final playlistItem = PlaylistItem(
              id: const Uuid().v4(),
              playlistId: widget.playlist.id,
              itemId: item.id,
              addedAt: DateTime.now(),
            );
            await provider.addPlaylistItem(playlistItem);
            if (!mounted) return;
            setState(() {
              _existingItemIds.add(item.id);
            });
          }
        } catch (error) {
          if (mounted) {
            ToastUtil.show(
              this.context,
              databaseWriteErrorMessage(error).tr,
            );
          }
        } finally {
          _busyItemIds.remove(item.id);
        }
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isAdded
              ? colors.surfaceContainerHighest.withValues(alpha: 0.5)
              : colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isAdded
                ? colors.outlineVariant.withValues(alpha: 0.2)
                : colors.outlineVariant.withValues(alpha: 0.5),
            width: 0.5,
          ),
        ),
        child: Row(
          children: [
            // 封面
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 40,
                height: 56,
                child: item.coverPath != null && item.coverPath!.isNotEmpty
                    ? FadeInLocalImage(
                        path: item.coverPath,
                        fit: BoxFit.cover,
                        errorWidget: _buildPlaceholder(item.type, colors),
                      )
                    : _buildPlaceholder(item.type, colors),
              ),
            ),
            const SizedBox(width: 10),
            // 信息
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (type == 'all') ...[
                        _buildTypeTag(item.type, colors),
                        const SizedBox(width: 5),
                      ],
                      Flexible(
                        child: Text(item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: isAdded
                                    ? colors.onSurface.withValues(alpha: 0.4)
                                    : colors.onSurface)),
                      ),
                    ],
                  ),
                  if (item.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(item.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11,
                            color: colors.onSurface.withValues(alpha: 0.35))),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (item.rating != null)
              AnimatedStarRating(
                  rating: item.rating!, starSize: 10, showNumber: true)
            else if (!isAdded)
              const SizedBox(width: 40),
            if (isAdded) ...[
              const SizedBox(width: 6),
              Text('已添加'.tr, style: TextStyle(fontSize: 11, color: colors.onSurface.withValues(alpha: 0.45))),
              const SizedBox(width: 4),
              Icon(Icons.check_circle, size: 18, color: colors.primary),
            ] else if (_batchMode) ...[
              const SizedBox(width: 8),
              Icon(_selectedItemIds.contains(item.id) ? Icons.check_box : Icons.check_box_outline_blank,
                  color: _selectedItemIds.contains(item.id) ? colors.primary : colors.outline),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTypeTag(String itemType, ColorScheme colors) {
    final label = switch (itemType) {
      'movie' => '影视',
      'book' => '书籍',
      'game' => '游戏',
      _ => itemType,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(label.tr,
          style: TextStyle(
              fontSize: 9, color: colors.onSurface.withValues(alpha: 0.45))),
    );
  }

  Widget _buildPlaceholder(String type, ColorScheme colors) {
    final icon = switch (type) {
      'movie' => Icons.movie_outlined,
      'book' => Icons.menu_book_outlined,
      'game' => Icons.sports_esports_outlined,
      _ => Icons.list_outlined,
    };
    return Container(
      color: colors.surfaceContainerHighest,
      child: Center(
          child: Icon(icon,
              size: 18, color: colors.onSurface.withValues(alpha: 0.25))),
    );
  }
}

class _SelectableItem {
  final String id;
  final String title;
  final String? coverPath;
  final double? rating;
  final String subtitle;
  final String type;
  final List<String> tags;
  final List<String> searchValues;

  _SelectableItem({
    required this.id,
    required this.title,
    this.coverPath,
    this.rating,
    this.subtitle = '',
    required this.type,
    this.tags = const [],
    this.searchValues = const [],
  });
}
