import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import '../../data/gallery/gallery_dao.dart';
import '../../models/data_models.dart';
import '../../services/cloud/cloud_explore_service.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/fade_in_local_image.dart';
import 'gallery_viewer_page.dart';
import '../../l10n/app_strings.dart';

/// 类别显示名映射
const _categoryLabels = {
  'movie_poster': '影视海报',
  'movie_posters': '海报墙',
  'book_cover': '书籍封面',
  'note_image': '笔记图片',
  'game_cover': '游戏封面',
  'game_screenshot': '游戏截图',
  'movie_review_image': '影评图片',
  'book_review_image': '书评图片',
  'game_review_image': '游戏评价图片',
  'movie_episode_image': '分集截图',
  'book_chapter_image': '章节配图',
  'game_level_image': '关卡截图',
  'person_photo': '人物头像',
  'person_poster': '人物海报',
  'movie_character': '影视角色',
  'book_character': '书籍角色',
  'game_character': '游戏角色',
};

class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key});

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> {
  final GalleryDao _dao = GalleryDao();
  List<GalleryItem> _allItems = [];
  bool _loading = true;
  String? _error;
  String? _selectedCategory; // null = 全部
  bool _searching = false;
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadImages();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// 任一媒体域上云即整页走云端聚合接口（服务端已扁平化 16 类图片并关联自定义名）
  bool get _anyCloud =>
      UserPrefs().cloudMovieMode ||
      UserPrefs().cloudBookMode ||
      UserPrefs().cloudGameMode ||
      UserPrefs().cloudNoteMode;

  Future<List<GalleryItem>> _fetchImages() async {
    if (!_anyCloud) return _dao.getAllImages();

    final cloudItems = await CloudExploreService.instance.fetchGallery();
    final localPersonItems = (await _dao.getAllImages())
        .where((item) => item.entityType == 'person');
    final paths = cloudItems.map((item) => item.path).toSet();
    final items = [
      ...cloudItems,
      ...localPersonItems.where((item) => paths.add(item.path)),
    ];
    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  Future<void> _loadImages() async {
    try {
      final items = await _fetchImages();
      if (!mounted) return;
      setState(() {
        _allItems = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '加载失败：{e}'.trf({'e': e});
        _loading = false;
      });
    }
  }

  List<GalleryItem> get _filteredItems {
    var items = _allItems;
    if (_selectedCategory != null) {
      items = items.where((i) => i.category == _selectedCategory).toList();
    }
    // 按标题搜索：自定义名、影视/书籍/游戏/笔记标题，角色图再匹配父作品标题
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      items = items
          .where((i) =>
              (i.customTitle?.toLowerCase().contains(q) ?? false) ||
              i.entityTitle.toLowerCase().contains(q) ||
              (i.parentTitle?.toLowerCase().contains(q) ?? false))
          .toList();
    }
    return items;
  }

  List<String> get _availableCategories {
    final set = _allItems.map((i) => i.category).toSet();
    // 按预定义顺序排列
    return _categoryLabels.keys.where((k) => set.contains(k)).toList();
  }

  void _openPreview(int index) {
    final items = _filteredItems;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GalleryViewerPage(items: items, initialIndex: index),
      ),
    ).then((_) => _loadImages()); // 预览页可能重命名图片，返回后刷新
  }

  /// 搜索按钮向左展开为药丸输入框（与影评浏览页同款交互）
  Widget _buildSearchAction(ColorScheme colors) {
    final searchWidth =
        (MediaQuery.of(context).size.width - 132).clamp(180.0, 320.0);
    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.centerRight,
      child: _searching
          ? Container(
              width: searchWidth,
              height: 40,
              margin: const EdgeInsets.only(left: 8),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  Icon(Icons.search,
                      size: 19, color: colors.onSurface.withValues(alpha: 0.4)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      autofocus: true,
                      cursorColor: colors.primary,
                      style: TextStyle(color: colors.onSurface, fontSize: 14),
                      decoration: InputDecoration(
                        hintText: '搜索图片标题...'.tr,
                        hintStyle: TextStyle(
                            fontSize: 13,
                            color: colors.onSurface.withValues(alpha: 0.35)),
                        isDense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 10),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                        filled: false,
                      ),
                      onChanged: (v) => setState(() => _searchQuery = v.trim()),
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      _searchController.clear();
                      FocusManager.instance.primaryFocus?.unfocus();
                      setState(() {
                        _searchQuery = '';
                        _searching = false;
                      });
                    },
                    child: Icon(Icons.close,
                        size: 17,
                        color: colors.onSurface.withValues(alpha: 0.45)),
                  ),
                ],
              ),
            )
          : IconButton(
              icon: const Icon(Icons.search),
              tooltip: '搜索'.tr,
              onPressed: () => setState(() => _searching = true),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('图库'.tr),
        actions: [
          if (!_loading && _allItems.isNotEmpty) _buildSearchAction(colors),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.error)),
                        const SizedBox(height: 12),
                        FilledButton.tonal(
                          onPressed: () {
                            setState(() {
                              _loading = true;
                              _error = null;
                            });
                            _loadImages();
                          },
                          child: Text('重试'.tr),
                        ),
                      ],
                    ),
                  ),
                )
              : _allItems.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.photo_library_outlined,
                              size: 64,
                              color: colors.onSurface.withValues(alpha: 0.2)),
                          const SizedBox(height: 12),
                          Text('还没有保存过图片'.tr,
                              style: TextStyle(
                                  color:
                                      colors.onSurface.withValues(alpha: 0.5))),
                        ],
                      ),
                    )
                  : _filteredItems.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.search_off,
                                  size: 56,
                                  color:
                                      colors.onSurface.withValues(alpha: 0.2)),
                              const SizedBox(height: 12),
                              Text('未找到相关内容'.tr,
                                  style: TextStyle(
                                      color: colors.onSurface
                                          .withValues(alpha: 0.5))),
                            ],
                          ),
                        )
                      : CustomScrollView(
                          slivers: [
                            // 类别筛选条
                            if (_availableCategories.length > 1)
                              SliverToBoxAdapter(
                                child: SizedBox(
                                  height: 44,
                                  child: ListView(
                                    scrollDirection: Axis.horizontal,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 6),
                                    children: [
                                      _buildChip(null, '全部'.tr, colors),
                                      ..._availableCategories.map((c) =>
                                          _buildChip(
                                              c,
                                              (_categoryLabels[c] ?? c).tr,
                                              colors)),
                                    ],
                                  ),
                                ),
                              ),
                            // 瀑布流网格（小红书式宽松留白）
                            SliverPadding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              sliver: SliverMasonryGrid.count(
                                crossAxisCount: 2,
                                mainAxisSpacing: 18,
                                crossAxisSpacing: 14,
                                childCount: _filteredItems.length,
                                itemBuilder: (context, index) {
                                  final item = _filteredItems[index];
                                  return _buildCard(item, index, colors);
                                },
                              ),
                            ),
                            // 底部计数
                            SliverToBoxAdapter(
                              child: SafeArea(
                                top: false,
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 16),
                                  child: Center(
                                    child: Text(
                                      '共 {n} 张图片'
                                          .trf({'n': _filteredItems.length}),
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: colors.onSurface
                                              .withValues(alpha: 0.5)),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
    );
  }

  Widget _buildCard(GalleryItem item, int index, ColorScheme colors) {
    final categoryLabel = _categoryLabels[item.category] ?? item.category;
    // 自定义名优先，无则用来源标题
    final title = (item.customTitle != null && item.customTitle!.isNotEmpty)
        ? item.customTitle!
        : (item.entityTitle.isNotEmpty ? item.entityTitle : '未命名'.tr);
    return GestureDetector(
      onTap: () => _openPreview(index),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 图片（按真实比例显示）
          _GalleryImageCard(
            path: item.path,
            fallbackAspectRatio: _aspectRatioFor(item.category),
            colors: colors,
          ),
          const SizedBox(height: 8),
          // 类别标签
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(2),
            ),
            child: Text(
              categoryLabel.tr,
              style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: colors.onSurface.withValues(alpha: 0.6)),
            ),
          ),
          const SizedBox(height: 4),
          // 标题
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: colors.onSurface),
          ),
          // 角色图片显示父作品
          if (item.parentTitle != null && item.parentTitle!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              item.parentTitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 11,
                  color: colors.onSurface.withValues(alpha: 0.45)),
            ),
          ],
        ],
      ),
    );
  }

  /// 不同类别用作加载占位的默认宽高比；图片真实尺寸读出后会被覆盖
  double _aspectRatioFor(String category) {
    switch (category) {
      case 'movie_poster':
      case 'book_cover':
      case 'game_cover':
        return 2 / 3; // 竖版海报/封面
      case 'movie_posters':
        return 2 / 3;
      case 'person_photo':
      case 'person_poster':
      case 'movie_character':
      case 'book_character':
      case 'game_character':
        return 3 / 4; // 人物照
      case 'game_screenshot':
        return 16 / 9; // 横版截图
      case 'note_image':
        return 1 / 1; // 笔记图片方形
      case 'movie_review_image':
      case 'book_review_image':
      case 'game_review_image':
        return 1 / 1; // 评价图片方形占位（真实尺寸读出后覆盖）
      case 'movie_episode_image':
      case 'book_chapter_image':
      case 'game_level_image':
        return 16 / 9; // 分集/章节/关卡截图
      default:
        return 3 / 4;
    }
  }

  Widget _buildChip(String? category, String label, ColorScheme colors) {
    final selected = _selectedCategory == category;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) =>
            setState(() => _selectedCategory = selected ? null : category),
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 4),
      ),
    );
  }
}

/// 读取本地图片真实宽高，按真实比例显示；未读出前用 fallback 占位。
class _GalleryImageCard extends StatefulWidget {
  final String path;
  final double fallbackAspectRatio;
  final ColorScheme colors;

  const _GalleryImageCard({
    required this.path,
    required this.fallbackAspectRatio,
    required this.colors,
  });

  @override
  State<_GalleryImageCard> createState() => _GalleryImageCardState();
}

class _GalleryImageCardState extends State<_GalleryImageCard> {
  /// 会话级真实宽高比缓存：滚动重建时直接命中，避免先用占位比例布局、
  /// 解码完成后高度突变导致瀑布流整体重排（图片位置跳动）
  static final Map<String, double> _ratioCache = {};

  double? _aspectRatio;

  @override
  void initState() {
    super.initState();
    _aspectRatio = _ratioCache[widget.path];
    if (_aspectRatio == null) _resolveAspectRatio();
  }

  @override
  void didUpdateWidget(_GalleryImageCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _aspectRatio = _ratioCache[widget.path];
      if (_aspectRatio == null) _resolveAspectRatio();
    }
  }

  Future<void> _resolveAspectRatio() async {
    final path = widget.path;
    try {
      if (path.startsWith('http')) {
        // 网络图片不解析尺寸，直接用占位比例
        return;
      }
      final file = File(path);
      if (!await file.exists()) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final decoded = await decodeImageFromList(bytes);
      try {
        if (!mounted) return;
        if (decoded.width > 0 && decoded.height > 0) {
          final ratio = decoded.width / decoded.height;
          if (_ratioCache.length >= 1000) {
            _ratioCache.remove(_ratioCache.keys.first);
          }
          _ratioCache[path] = ratio;
          setState(() => _aspectRatio = ratio);
        }
      } finally {
        decoded.dispose();
      }
    } catch (_) {
      // 解析失败则保留占位比例
    }
  }

  @override
  Widget build(BuildContext context) {
    final ratio = _aspectRatio ?? widget.fallbackAspectRatio;
    return AspectRatio(
      aspectRatio: ratio,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: FadeInLocalImage(
          path: widget.path,
          fit: BoxFit.cover,
          errorWidget: Container(
            color: widget.colors.surfaceContainerHighest,
            child: Icon(Icons.broken_image_outlined,
                color: widget.colors.onSurface.withValues(alpha: 0.3)),
          ),
        ),
      ),
    );
  }
}
