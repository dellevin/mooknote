import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../models/data_models.dart';
import '../../utils/user_prefs.dart';
import '../../utils/markdown_utils.dart';
import '../../widgets/note_list_item.dart';
import '../../widgets/shimmer_skeleton.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/entrance_slide_up.dart';
import '../../utils/responsive.dart';
import '../../utils/toast_util.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/detail_popup.dart';
import 'note_detail_page.dart';
import '../../l10n/app_strings.dart';

/// 笔记标签页（分页 + 触底加载）
class NoteTabPage extends StatefulWidget {
  const NoteTabPage({super.key});

  @override
  State<NoteTabPage> createState() => _NoteTabPageState();
}

class _NoteTabPageState extends State<NoteTabPage> {
  final List<Note> _items = [];
  bool _hasMore = true;
  bool _isLoading = false;
  bool _loadError = false; // 首屏请求失败（云模式网络/鉴权异常），展示错误+重试
  int _offset = 0;
  late ScrollController _scrollController;
  AppProvider? _provider;
  int _layoutStyle = 0;
  bool _initialized = false;
  int _lastScrollSignal = 0;
  int _prevNoteCount = -1;
  int _prevSortMode = -1;
  int _lastEditRefreshCounter = 0;

  /// 入场动画：仅首屏批次播放，_entranceSeen 保证滚动回收重建不重播
  int _entranceBatchCount = 0;
  final Set<int> _entranceSeen = {};
  int _entranceGeneration = 0;
  bool? _wasTabActive;

  @override
  void initState() {
    super.initState();
    _layoutStyle = UserPrefs().noteLayoutStyle;
    _scrollController = ScrollController()..addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<AppProvider>();
      _provider = provider;
      provider.addListener(_onDataChanged);
      _wasTabActive = provider.mainTabIndex == 2;
      provider.addListener(_onTabActiveChanged);
      _loadFirst();
    });
  }

  @override
  void dispose() {
    _provider?.removeListener(_onDataChanged);
    _provider?.removeListener(_onTabActiveChanged);
    _scrollController.dispose();
    super.dispose();
  }

  void _onDataChanged() {
    if (!_initialized || !mounted) return;
    final provider = context.read<AppProvider>();

    if (provider.scrollToTopSignal != _lastScrollSignal && provider.scrollToTopSignal > 0) {
      _lastScrollSignal = provider.scrollToTopSignal;
      if (_scrollController.hasClients) {
        _scrollController.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    }

    // 仅在数据实际变化时刷新列表，避免底部导航栏显隐等UI变化误触发重载
    final countChanged = provider.notes.length != _prevNoteCount;
    final sortModeChanged = UserPrefs().noteSortMode != _prevSortMode;
    final editRefreshed = provider.editRefreshCounter > _lastEditRefreshCounter;
    if (editRefreshed && provider.lastEditedItemId != null) {
      // 就地更新被编辑的条目，不重置分页
      _lastEditRefreshCounter = provider.editRefreshCounter;
      _prevNoteCount = provider.notes.length;
      final editedId = provider.lastEditedItemId!;
      final idx = _items.indexWhere((n) => n.id == editedId);
      if (idx != -1) {
        final updated = provider.notes.where((n) => n.id == editedId).firstOrNull;
        if (updated != null) {
          setState(() { _items[idx] = updated; });
        }
      }
      return;
    }
    if (countChanged || sortModeChanged || editRefreshed) {
      _prevSortMode = UserPrefs().noteSortMode;
      _prevNoteCount = provider.notes.length;
      _loadFirst();
    }
    if (editRefreshed) {
      _lastEditRefreshCounter = provider.editRefreshCounter;
    }
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  int _loadSeq = 0;

  Future<void> _loadFirst() async {
    final seq = ++_loadSeq;
    _initialized = true;
    setState(() { _isLoading = true; _loadError = false; _offset = 0; _hasMore = true; });
    final sortMode = UserPrefs().noteSortMode;
    try {
      final list = await context.read<AppProvider>().loadNotesPaged(offset: 0, sortMode: sortMode, limit: AppProvider.firstPageSize);
      if (!mounted || seq != _loadSeq) return;
      setState(() { _items.clear(); _items.addAll(list); _offset = list.length; _hasMore = list.length >= AppProvider.firstPageSize; _isLoading = false; _loadError = false; _entranceGeneration++; _entranceBatchCount = list.length; _entranceSeen.clear(); });
    } catch (e) {
      debugPrint('[NoteTab] 首屏加载失败: $e');
      if (!mounted || seq != _loadSeq) return;
      setState(() { _isLoading = false; _hasMore = false; _loadError = true; });
    }
  }

  Future<void> _loadMore() async {
    if (_isLoading || !_hasMore) return;
    final seq = ++_loadSeq;
    setState(() => _isLoading = true);
    final sortMode = UserPrefs().noteSortMode;
    try {
      final list = await context.read<AppProvider>().loadNotesPaged(offset: _offset, sortMode: sortMode);
      if (!mounted || seq != _loadSeq) return;
      setState(() { _items.addAll(list); _offset += list.length; _hasMore = list.length >= 20; _isLoading = false; });
    } catch (e) {
      debugPrint('[NoteTab] 分页加载失败: $e');
      if (!mounted || seq != _loadSeq) return;
      // 保留 _hasMore，滚动可再次触发；云模式下给出可见提示
      if (context.read<AppProvider>().isCloudNoteMode) {
        ToastUtil.show(context, '加载失败，请检查网络'.tr);
      }
      setState(() => _isLoading = false);
    }
  }

  void _onNoteTap(Note note) {
    if (Breakpoint.isTablet(context)) {
      showDetailPopup(context, NoteDetailPage(note: note, embedded: true));
    } else {
      Navigator.pushNamed(context, '/note-detail', arguments: note);
    }
  }

  /// 首屏条目包装上飞入场动画；分页加载与滚动回收的条目不重播
  Widget _entranceWrap(int index, Widget child) => EntranceSlideUp(
        index: index,
        generation: _entranceGeneration,
        animate: index < _entranceBatchCount && _entranceSeen.add(index),
        child: child,
      );

  void _onTabActiveChanged() {
    if (!mounted) return;
    final active = context.read<AppProvider>().mainTabIndex == 2;
    if (active && _wasTabActive == false) _replayEntrance();
    _wasTabActive = active;
  }

  /// 切回笔记 Tab：当前条目重播一次上飞入场动画
  void _replayEntrance() {
    if (_items.isEmpty) return;
    setState(() {
      _entranceGeneration++;
      _entranceBatchCount = _items.length;
      _entranceSeen.clear();
    });
  }

  Future<void> _refresh() async {
    await context.read<AppProvider>().loadNotes();
    await _loadFirst();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Consumer<AppProvider>(builder: (context, provider, _) {
      if (_items.isEmpty && _isLoading) return _buildSkeleton();
      if (_items.isEmpty && _loadError) {
        return RefreshIndicator(onRefresh: _refresh, color: colors.primary, backgroundColor: colors.surface,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: [_buildErrorState()]));
      }
      if (_items.isEmpty) {
        return RefreshIndicator(onRefresh: _refresh, color: colors.primary, backgroundColor: colors.surface,
            child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: [_buildEmptyState(context)]));
      }
      return _buildContent();
    });
  }

  Widget _buildContent() {
    if (_layoutStyle == 1) return _buildWaterfallView();
    if (_layoutStyle == 2) return _buildTimelineView();
    return _buildListView();
  }

  Widget _buildSkeleton() {
    switch (_layoutStyle) {
      case 1: return _buildWaterfallSkeleton();
      case 2: return const NoteSkeletonTimeline();
      default: return const NoteSkeletonList();
    }
  }

  Widget _buildWaterfallSkeleton() {
    final colors = Theme.of(context).colorScheme;
    return SingleChildScrollView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: List.generate(2, (_) => Expanded(
        child: Column(children: List.generate(4, (_) => Container(margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(10),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6, offset: const Offset(0, 2))]),
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ShimmerSkeleton(width: double.infinity, height: 140, borderRadius: 10),
            Padding(padding: EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ShimmerSkeleton(width: double.infinity, height: 14), SizedBox(height: 6),
              ShimmerSkeleton(width: double.infinity, height: 12), SizedBox(height: 6),
              ShimmerSkeleton(width: 60, height: 10),
            ])),
          ]),
        ))),
      ))),
    );
  }

  Widget _buildListView() {
    final colors = Theme.of(context).colorScheme;
    return RefreshIndicator(onRefresh: _refresh, color: colors.primary, backgroundColor: colors.surface,
      child: ListView.builder(controller: _scrollController, physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 100),
        itemCount: _items.length + (_hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _items.length) return _buildLoadMore();
          return _entranceWrap(
            index,
            NoteListItem(
              note: _items[index],
              onTap: () => _onNoteTap(_items[index]),
              onChanged: _loadFirst,
            ),
          );
        },
      ),
    );
  }

  Widget _buildTimelineView() {
    final colors = Theme.of(context).colorScheme;
    return RefreshIndicator(onRefresh: _refresh, color: colors.primary, backgroundColor: colors.surface,
      child: ListView.builder(controller: _scrollController, physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
        itemCount: _items.length + (_hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _items.length) return _buildLoadMore();
          return _entranceWrap(index, _buildTimelineItem(_items[index]));
        },
      ),
    );
  }

  Widget _buildTimelineItem(Note note) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Color.alphaBlend(
      colors.onSurface.withValues(alpha: isDark ? 0.04 : 0.022),
      colors.surface,
    );
    return GestureDetector(
      onTap: () => _onNoteTap(note),
      onLongPress: () => _showNoteActions(note),
      child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: 40, child: Column(children: [
          Container(width: 10, height: 10,
              decoration: BoxDecoration(color: colors.primary, shape: BoxShape.circle, border: Border.all(color: colors.surface, width: 2))),
          Expanded(child: Container(width: 1, color: colors.outline)),
        ])),
        Expanded(child: Container(margin: const EdgeInsets.only(bottom: 16), padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: cardColor, borderRadius: BorderRadius.circular(8)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(child: Text(_formatFullDate(note.updatedAt), style: TextStyle(fontSize: 11, color: colors.onSurface.withValues(alpha: 0.4)))),
              if (note.isPinned) Icon(Icons.push_pin, size: 14, color: colors.primary),
            ]),
            if (note.title.isNotEmpty) ...[const SizedBox(height: 6),
              Text(note.title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: colors.onSurface), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
            const SizedBox(height: 6),
            Text(_getPreviewText(note), maxLines: 2, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: colors.onSurface.withValues(alpha: 0.5), height: 1.5)),
            if (note.tags.isNotEmpty) ...[const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 4, children: note.tags.map((tag) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(4)),
                child: Text(tag, style: TextStyle(fontSize: 10, color: colors.onSurface.withValues(alpha: 0.4))),
              )).toList()),
            ],
          ]),
        )),
      ])),
    );
  }

  String _formatFullDate(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

  Widget _buildWaterfallView() {
    return LayoutBuilder(builder: (context, constraints) {
      final colCount = responsiveCrossAxisCount(constraints.maxWidth, minItemWidth: 160, minCount: 2, maxCount: 4);
      // MasonryGridView 按需构建卡片，替代原来一次性展开全部笔记的 Row+Column
      return MasonryGridView.count(
        controller: _scrollController,
        crossAxisCount: colCount,
        mainAxisSpacing: 0, // 卡片自带 bottom margin 8
        crossAxisSpacing: 8,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 80),
        itemCount: _items.length + (_hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _items.length) return _buildLoadMore();
          return _entranceWrap(index, _buildWaterfallCard(_items[index]));
        },
      );
    });
  }

  Widget _buildWaterfallCard(Note note) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Color.alphaBlend(
      colors.onSurface.withValues(alpha: isDark ? 0.04 : 0.022),
      colors.surface,
    );
    final contentText = _getPreviewText(note);
    final images = note.images;
    final hasImage = images.isNotEmpty;
    final extraCount = images.length - 1;
    return GestureDetector(
      onTap: () => _onNoteTap(note),
      onLongPress: () => _showNoteActions(note),
      child: Container(margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(color: cardColor, borderRadius: BorderRadius.circular(8),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6, offset: const Offset(0, 2))]),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (hasImage) Stack(children: [
            ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                child: FadeInLocalImage(path: images.first, fit: BoxFit.cover, errorWidget: const SizedBox.shrink())),
            if (extraCount > 0) Positioned(top: 6, right: 6,
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(10)),
                child: Text('+$extraCount', style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w600)),
              ),
            ),
          ]),
          Padding(padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (note.title.isNotEmpty) Text(note.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colors.onSurface, height: 1.3)),
              if (contentText.isNotEmpty && contentText != '(无内容)') ...[
                if (note.title.isNotEmpty) const SizedBox(height: 4),
                Text(contentText, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: colors.onSurface.withValues(alpha: 0.4), height: 1.4)),
              ],
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: Text(_formatTime(note.updatedAt),
                    style: TextStyle(fontSize: 10, color: colors.onSurface.withValues(alpha: 0.25)))),
                if (note.tags.isNotEmpty) Container(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(3)),
                  child: Text(note.tags.first, style: TextStyle(fontSize: 10, color: colors.onSurface.withValues(alpha: 0.4))),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  String _getPreviewText(Note note) {
    final text = markdownToPlainText(note.content);
    return text.isEmpty ? '(无内容)' : text;
  }

  String _formatTime(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return '刚刚'.tr;
    if (diff.inHours < 1) return '{n}分钟前'.trf({'n': diff.inMinutes});
    if (diff.inDays < 1) return '{n}小时前'.trf({'n': diff.inHours});
    if (diff.inDays < 7) return '{n}天前'.trf({'n': diff.inDays});
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  Widget _buildLoadMore() {
    return Padding(padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(child: _isLoading
          ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.primary))
          : Text('没有更多了'.tr, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3)))),
    );
  }

  void _showNoteActions(Note note) {
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 36, height: 4, decoration: BoxDecoration(color: colors.onSurface.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(width: 36, height: 36, decoration: BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
                child: Icon(note.isPinned ? Icons.push_pin_outlined : Icons.push_pin, size: 20, color: colors.onSurface.withValues(alpha: 0.6))),
            title: Text(note.isPinned ? '取消置顶'.tr : '置顶'.tr, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: colors.onSurface)),
            subtitle: Text(note.isPinned ? '取消置顶后按时间排序'.tr : '置顶后始终显示在最前'.tr, style: TextStyle(fontSize: 11, color: colors.onSurface.withValues(alpha: 0.4))),
            trailing: Icon(Icons.chevron_right, color: colors.onSurface.withValues(alpha: 0.25)),
            onTap: () async {
              Navigator.pop(ctx);
              await context.read<AppProvider>().toggleNotePin(note.id, !note.isPinned);
              _loadFirst();
            },
          ),
          Divider(height: 0.5, color: colors.outlineVariant),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(width: 36, height: 36, decoration: BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.delete_outline, size: 20, color: colors.error)),
            title: Text('删除'.tr, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: colors.error)),
            subtitle: Text('删除后可在回收站恢复'.tr, style: TextStyle(fontSize: 11, color: colors.onSurface.withValues(alpha: 0.4))),
            trailing: Icon(Icons.chevron_right, color: colors.onSurface.withValues(alpha: 0.25)),
            onTap: () {
              Navigator.pop(ctx);
              _showDeleteDialog(note);
            },
          ),
          const SizedBox(height: 12),
        ]),
      ),
    );
  }

  void _showDeleteDialog(Note note) {
    final colors = Theme.of(context).colorScheme;
    appDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface, elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('确认删除'.tr, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: colors.onSurface)),
        content: Text('确定要删除这条笔记吗？删除后可在回收站恢复。'.tr,
            style: TextStyle(fontSize: 14, color: colors.onSurface.withValues(alpha: 0.6), height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
            child: Text('取消'.tr, style: TextStyle(color: colors.onSurface.withValues(alpha: 0.6)))),
          ElevatedButton(
            onPressed: () async { await context.read<AppProvider>().removeNote(note.id); if (!ctx.mounted) return; Navigator.pop(ctx); if (mounted) _loadFirst(); },
            style: ElevatedButton.styleFrom(backgroundColor: colors.error, foregroundColor: colors.onError, elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
            child: Text('删除'.tr),
          ),
        ],
        actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }

  Widget _buildErrorState() {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 120),
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.cloud_off_rounded, size: 48, color: colors.onSurface.withValues(alpha: 0.25)),
          const SizedBox(height: 16),
          Text('加载失败，请检查网络'.tr,
              style: TextStyle(fontSize: 14, color: colors.onSurface.withValues(alpha: 0.45))),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: _loadFirst,
            child: Text('重试'.tr),
          ),
        ]),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return EmptyState(
      image: 'assets/png_notion/note_empty.png',
      message: '暂无笔记'.tr,
      actionLabel: '添加笔记',
      onAction: () => Navigator.pushNamed(context, '/note-form'),
    );
  }
}
