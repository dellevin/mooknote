import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import '../../l10n/app_strings.dart';
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/game_status_bar.dart';
import '../../widgets/game_list_item.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/year_grid_view.dart';
import '../../widgets/media_poster_grid_layout.dart';
import '../../widgets/animated_star_rating.dart';
import '../../widgets/media_progress_bar.dart';
import '../../widgets/shimmer_skeleton.dart';
import '../../widgets/top_fade_scrim.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/title_cover_placeholder.dart';
import '../../widgets/entrance_slide_up.dart';
import '../../utils/responsive.dart';
import '../../utils/status_labels.dart';
import '../../utils/toast_util.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/detail_popup.dart';
import 'game_detail_page.dart';

/// 游戏标签页（PageView 分页 + 触底加载），左右滑动丝滑切换
class GameTabPage extends StatefulWidget {
  const GameTabPage({super.key});

  @override
  State<GameTabPage> createState() => _GameTabPageState();
}

class _GameTabPageState extends State<GameTabPage> {
  late PageController _pageController;
  int _currentPage = 0; // PageView 当前页的唯一真源
  final GlobalKey _repaintKey = GlobalKey(); // 点击切换前截取旧页快照
  ui.Image? _switchSnapshot; // 旧页快照：叠在新页上淡出 → 交叉淡化
  int _pendingSwitchTarget = -1; // 切换途中防止重复调度
  int _lastModeSignature = -1; // 编码 wall 模式，检测墙/状态切换
  bool _modeInitialized = false; // 吞掉首次构建的伪"变化"

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    // 应用启动时保存的初始索引（可能 > 0）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = context.read<AppProvider>();
      final initial = _activeIndexFor(p).clamp(0, _pageCountFor(p) - 1);
      _currentPage = initial;
      if (_pageController.hasClients && initial != 0) {
        _pageController.jumpToPage(initial);
      }
    });
  }

  @override
  void dispose() {
    _switchSnapshot?.dispose();
    _pageController.dispose();
    super.dispose();
  }

  int _pageCountFor(AppProvider p) =>
      p.gameWallMode ? 1 : StatusLabels.visibleKeys('game').length;

  int _activeIndexFor(AppProvider p) => p.gameWallMode ? 0 : p.gameStatusIndex;

  int _modeSignature(AppProvider p) => p.gameWallMode ? 1 : 0;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final isWallMode = provider.gameWallMode;

    return Column(
      children: [
        if (!isWallMode && provider.gameStatusBarStyle != 4)
          const GameStatusBar(),
        Expanded(
          child: Stack(
            children: [
              _buildPageView(provider),
              if (!isWallMode) const TopFadeScrim(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPageView(AppProvider provider) {
    final wall = provider.gameWallMode;
    final pageCount = _pageCountFor(provider);
    final mode = wall ? 1 : 0;

    // (a) 首次构建作为基线，不当成模式切换
    if (!_modeInitialized) {
      _modeInitialized = true;
      _lastModeSignature = _modeSignature(provider);
    }
    // (b) 模式切换（墙 <-> 状态）：跳到第 0 页 + 重置索引
    else if (_modeSignature(provider) != _lastModeSignature) {
      _lastModeSignature = _modeSignature(provider);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_pageController.hasClients) return;
        _currentPage = 0;
        if (!wall) provider.setGameStatusIndex(0);
        _pageController.jumpToPage(0);
      });
    }
    // (c) 外部索引变化（bar 点击等）：快照交叉淡化切换，不经过中间页
    final target = _activeIndexFor(provider).clamp(0, pageCount - 1);
    if (pageCount > 1 &&
        _pageController.hasClients &&
        target != _currentPage &&
        target != _pendingSwitchTarget) {
      _pendingSwitchTarget = target;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_pageController.hasClients) {
          _pendingSwitchTarget = -1;
          return;
        }
        _crossFadeSwitchTo(target);
      });
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          key: _repaintKey,
          child: PageView.builder(
            controller: _pageController,
            itemCount: pageCount,
            allowImplicitScrolling: true, // 拖动时预构建相邻页 → 无白色空隙
            onPageChanged: (index) => _onPageChanged(index, provider),
            itemBuilder: (context, index) => _GameTabView(
              // 模式切换时全部重建；状态模式额外带上状态 key，使自定义排序导致
              // index 对应的状态变化时子页重建并重新加载，避免标签与数据错位
              key: ValueKey(mode == 0
                  ? '0-$index-${StatusLabels.visibleKeys('game')[index]}'
                  : '$mode-$index'),
              index: index,
              mode: mode,
            ),
          ),
        ),
        // 点击切换的交叉淡化层：旧页快照在新页上淡出，新页自然透出
        if (_switchSnapshot != null)
          IgnorePointer(
            child: TweenAnimationBuilder<double>(
              key: ValueKey(_switchSnapshot),
              tween: Tween(begin: 1, end: 0),
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOut,
              onEnd: _clearSnapshot,
              builder: (context, opacity, child) =>
                  Opacity(opacity: opacity, child: child),
              child: RawImage(image: _switchSnapshot, fit: BoxFit.fill),
            ),
          ),
      ],
    );
  }

  /// 点击切换：先给当前页截快照 → 瞬间跳到目标页（不过中间页）→ 快照淡出，新页透出
  Future<void> _crossFadeSwitchTo(int target) async {
    ui.Image? image;
    final renderObject = _repaintKey.currentContext?.findRenderObject();
    if (renderObject is RenderRepaintBoundary) {
      try {
        final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
        image = await renderObject.toImage(
            pixelRatio: devicePixelRatio > 2.0 ? 2.0 : devicePixelRatio);
      } catch (_) {
        image = null;
      }
    }
    if (!mounted || !_pageController.hasClients) {
      _pendingSwitchTarget = -1;
      image?.dispose();
      return;
    }
    _currentPage = target;
    _pageController.jumpToPage(target);
    _pendingSwitchTarget = -1;
    if (image != null) {
      final old = _switchSnapshot;
      setState(() => _switchSnapshot = image);
      old?.dispose();
    }
  }

  void _clearSnapshot() {
    if (!mounted || _switchSnapshot == null) return;
    setState(() {
      _switchSnapshot?.dispose();
      _switchSnapshot = null;
    });
  }

  void _onPageChanged(int index, AppProvider provider) {
    _currentPage = index;
    final wall = provider.gameWallMode;
    final cur = wall ? 0 : provider.gameStatusIndex;
    // 回显守卫：仅在真实拖动导致索引变化时推送，避免死循环
    if (cur != index) {
      if (!wall) provider.setGameStatusIndex(index);
    }
  }
}

/// 单页：独立持有列表数据、滚动与分页状态，滑走再滑回保留状态
class _GameTabView extends StatefulWidget {
  final int index; // 0..pageCount-1
  final int mode; // 0=status, 1=wall(墙)
  const _GameTabView({super.key, required this.index, required this.mode});

  @override
  State<_GameTabView> createState() => _GameTabViewState();
}

class _GameTabViewState extends State<_GameTabView>
    with AutomaticKeepAliveClientMixin {
  final List<Game> _items = [];
  bool _hasMore = true;
  bool _isLoading = false;
  bool _loadError = false; // 首屏请求失败（云模式网络/鉴权异常），展示错误+重试
  int _offset = 0;
  bool _initialized = false;
  late ScrollController _scrollController;
  AppProvider? _provider;
  int _lastScrollSignal = 0;
  int _lastEditRefreshCounter = 0;
  int _prevGameCount = -1;
  int _prevSortMode = -1;
  bool _lastShowProgress = false;
  // 年份网格按游玩年份分组时：每个游戏的最近通关年份（无通关记录由购买时间兜底）
  Map<String, int> _playYearByGameId = {};

  /// 入场动画：仅首屏批次播放，_entranceSeen 保证滚动回收重建不重播
  int _entranceBatchCount = 0;
  final Set<int> _entranceSeen = {};
  int _entranceGeneration = 0;
  bool? _wasTabActive;

  String? get _status =>
      widget.mode == 0 ? StatusLabels.visibleKeys('game')[widget.index] : null;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController()..addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = context.read<AppProvider>();
      _provider = p;
      _lastEditRefreshCounter = p.editRefreshCounter;
      _lastScrollSignal = p.scrollToTopSignal;
      _prevGameCount = p.gameTotal;
      _prevSortMode = UserPrefs().effectiveGameSortMode;
      _lastShowProgress = p.showGameProgress;
      p.addListener(_onDataChanged);
      _wasTabActive = p.mainTabIndex == 3;
      p.addListener(_onTabActiveChanged);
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
    final p = context.read<AppProvider>();

    if (p.showGameProgress != _lastShowProgress) {
      _lastShowProgress = p.showGameProgress;
      if (_lastShowProgress) _loadProgressFor(_items);
    }

    // 回到顶部信号：每页滚自己的 controller
    if (p.scrollToTopSignal != _lastScrollSignal) {
      _lastScrollSignal = p.scrollToTopSignal;
      if (_scrollController.hasClients) {
        _scrollController.animateTo(0,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    }

    // 就地编辑：更新本页匹配项；状态变更则移出本页，不重置分页
    if (p.editRefreshCounter > _lastEditRefreshCounter &&
        p.lastEditedItemId != null) {
      _lastEditRefreshCounter = p.editRefreshCounter;
      _prevGameCount = p.gameTotal;
      // 年份网格按游玩年份分组：通关记录在子表，就地更新主表条目不会刷新分组与排序
      if (UserPrefs().gameLayoutStyle == 3 &&
          UserPrefs().gameYearGridBasis == 1) {
        _loadFirst();
        return;
      }
      final id = p.lastEditedItemId!;
      final idx = _items.indexWhere((g) => g.id == id);
      final updated = p.games.where((g) => g.id == id).firstOrNull;
      if (updated != null) {
        if (_status != null && updated.status != _status) {
          // 状态已变更，从当前列表移除
          if (idx != -1) {
            setState(() {
              _items.removeAt(idx);
              _offset = (_offset - 1).clamp(0, _offset);
            });
          }
        } else if (idx != -1) {
          setState(() {
            _items[idx] = updated;
          });
        } else {
          // 编辑后归入本页：重新拉取以保证位置与分页正确
          _loadFirst();
        }
      } else if (idx != -1) {
        // 游戏已被删除，从列表移除
        setState(() {
          _items.removeAt(idx);
          _offset = (_offset - 1).clamp(0, _offset);
        });
      }
      return;
    }

    // 排序/数量变化才重新拉取（布局变化由 context.select 原地重渲染）
    final sortChanged = UserPrefs().effectiveGameSortMode != _prevSortMode;
    final countChanged = p.gameTotal != _prevGameCount;
    if (sortChanged || countChanged) {
      _prevSortMode = UserPrefs().effectiveGameSortMode;
      _prevGameCount = p.gameTotal;
      _loadFirst();
    }
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  /// 年份网格会把新分页回填进上方分组，底部涨幅可能很小：
  /// 加载后触底条件仍满足，但位置没变不会再有滚动通知，分页就此停摆。
  /// 故每页加载完隔一帧复查，仍在触发区内就继续链式加载。
  void _scheduleChainLoad() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isLoading || !_hasMore) return;
      if (!_scrollController.hasClients) return;
      final pos = _scrollController.position;
      if (pos.pixels >= pos.maxScrollExtent - 200) _loadMore();
    });
  }

  int _loadSeq = 0;

  Future<void> _loadProgressFor(Iterable<Game> items) async {
    final provider = context.read<AppProvider>();
    if (!provider.showGameProgress) return;
    try {
      await provider.loadGameProgressSummaries(items.map((item) => item.id));
    } catch (e) {
      debugPrint('[GameTab] 关卡进度加载失败: $e');
    }
  }

  Future<void> _loadFirst() async {
    final seq = ++_loadSeq;
    final provider = context.read<AppProvider>();
    final sortMode = UserPrefs().effectiveGameSortMode;
    _initialized = true;
    setState(() {
      _isLoading = true;
      _loadError = false;
      _offset = 0;
      _hasMore = true;
    });
    try {
      final list = await provider.loadGamesPaged(
          status: _status,
          offset: 0,
          sortMode: sortMode,
          limit: AppProvider.firstPageSize);
      var playYears = <String, int>{};
      if (UserPrefs().gameLayoutStyle == 3 &&
          UserPrefs().gameYearGridBasis == 1) {
        final completions = await provider.getGameCompletionsMap();
        for (final e in completions.entries) {
          DateTime? latest;
          for (final c in e.value) {
            if (c.isDeleted) continue;
            if (latest == null || c.completionDate.isAfter(latest)) {
              latest = c.completionDate;
            }
          }
          if (latest != null) playYears[e.key] = latest.year;
        }
      }
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _playYearByGameId = playYears;
        _items.clear();
        _items.addAll(list);
        _offset = list.length;
        _hasMore = list.length >= AppProvider.firstPageSize;
        _isLoading = false;
        _loadError = false;
        _entranceGeneration++;
        _entranceBatchCount = list.length;
        _entranceSeen.clear();
      });
      _loadProgressFor(list);
      _scheduleChainLoad();
    } catch (e) {
      debugPrint('[GameTab] 首屏加载失败: $e');
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _isLoading = false;
        _hasMore = false;
        _loadError = true;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_isLoading || !_hasMore) return;
    final seq = ++_loadSeq;
    setState(() => _isLoading = true);
    final provider = context.read<AppProvider>();
    final sortMode = UserPrefs().effectiveGameSortMode;
    try {
      final list = await provider.loadGamesPaged(
          status: _status, offset: _offset, sortMode: sortMode);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _items.addAll(list);
        _offset += list.length;
        _hasMore = list.length >= 20;
        _isLoading = false;
      });
      _loadProgressFor(list);
      _scheduleChainLoad();
    } catch (e) {
      debugPrint('[GameTab] 分页加载失败: $e');
      if (!mounted || seq != _loadSeq) return;
      // 保留 _hasMore，滚动可再次触发；云模式下给出可见提示
      if (context.read<AppProvider>().isCloudGameMode) {
        ToastUtil.show(context, '加载失败，请检查网络'.tr);
      }
      setState(() => _isLoading = false);
    }
  }

  Future<void> _refresh() async {
    final provider = context.read<AppProvider>();
    await provider.loadGames();
    await _loadFirst();
  }

  void _onGameTap(Game game) {
    if (Breakpoint.isTablet(context)) {
      showDetailPopup(context, GameDetailPage(game: game, embedded: true));
    } else {
      Navigator.pushNamed(context, '/game-detail', arguments: game);
    }
  }

  /// 首屏条目包装上飞入场动画；分页加载与滚动回收的条目不重播
  Widget _entranceWrap(int index, Widget child) => EntranceSlideUp(
        index: index,
        generation: _entranceGeneration,
        animate:
            index < _entranceBatchCount && _entranceSeen.add(index),
        child: child,
      );

  void _onTabActiveChanged() {
    if (!mounted) return;
    final active = context.read<AppProvider>().mainTabIndex == 3;
    if (active && _wasTabActive == false) _replayEntrance();
    _wasTabActive = active;
  }

  /// 切回游戏 Tab：当前条目重播一次上飞入场动画
  void _replayEntrance() {
    if (_items.isEmpty) return;
    setState(() {
      _entranceGeneration++;
      _entranceBatchCount = _items.length;
      _entranceSeen.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = Theme.of(context).colorScheme;
    final layoutStyle =
        context.select<AppProvider, int>((p) => p.gameLayoutStyle);
    context.select<AppProvider, bool>((p) => p.showGameTitle);
    context.select<AppProvider, bool>((p) => p.showGameRating);
    context.select<AppProvider, bool>((p) => p.showGameProgress);
    context.select<AppProvider, int>((p) => p.gameProgressRevision);
    context.select<AppProvider, int>((p) => p.gameCardTitleAlign);
    context.select<AppProvider, int>((p) => p.gameCardRatingAlign);

    final content = () {
      if (_items.isEmpty && _isLoading) return _buildSkeleton(layoutStyle);
      if (_items.isEmpty && _loadError) {
        return RefreshIndicator(
          onRefresh: _refresh,
          color: colors.primary,
          backgroundColor: colors.surface,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [_buildErrorState()],
          ),
        );
      }
      if (_items.isEmpty) {
        return RefreshIndicator(
          onRefresh: _refresh,
          color: colors.primary,
          backgroundColor: colors.surface,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [_buildEmptyState()],
          ),
        );
      }
      return RefreshIndicator(
        onRefresh: _refresh,
        color: colors.primary,
        backgroundColor: colors.surface,
        child: layoutStyle == 1
            ? _buildListView()
            : layoutStyle == 2
                ? _buildCoverCardView()
                : layoutStyle == 3
                    ? _buildYearGridView()
                    : _buildGridView(),
      );
    }();
    return content;
  }

  MediaPosterGridLayout _posterGridLayout() {
    return MediaPosterGridLayout.of(
      context,
      showTitle: context.select<AppProvider, bool>((p) => p.showGameTitle),
      showRating: context.select<AppProvider, bool>((p) => p.showGameRating),
      showProgress: context.select<AppProvider, bool>((p) => p.showGameProgress),
    );
  }

  Widget _buildGridView() {
    final layout = _posterGridLayout();
    return LayoutBuilder(
      builder: (context, constraints) {
        final fixedCount =
            context.select<AppProvider, int>((p) => p.gameGridCount);
        final crossAxisCount = fixedCount > 0
            ? fixedCount
            : responsiveCrossAxisCount(constraints.maxWidth, minItemWidth: 110);
        return GridView.builder(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisExtent: layout.itemExtent(
                (constraints.maxWidth - 32 - 12 * (crossAxisCount - 1)) /
                    crossAxisCount),
            crossAxisSpacing: 12,
            mainAxisSpacing: 16,
          ),
          itemCount: _items.length + (_hasMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index >= _items.length) return _buildLoadMoreIndicator();
            final item = _items[index];
            return _entranceWrap(
              index,
              GameListItem(
                gridLayout: layout,
                game: item,
                onTap: () => _onGameTap(item),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildListView() {
    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
      itemCount: _items.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= _items.length) return _buildLoadMoreIndicator();
        return _entranceWrap(index, _buildListCard(_items[index]));
      },
    );
  }

  /// 年份网格：按所选年份依据（发售/游玩）倒序分段，无年份归入"其他"
  Widget _buildYearGridView() {
    final layout = _posterGridLayout();
    final fixedCount = context.select<AppProvider, int>((p) => p.gameGridCount);
    final byPlayYear = UserPrefs().gameYearGridBasis == 1;
    return YearGridView<Game>(
      itemExtentBuilder: layout.itemExtent,
      items: _items,
      yearOf: (g) => byPlayYear
          ? (_playYearByGameId[g.id] ?? g.purchaseDate?.year)
          : g.releaseDate?.year,
      controller: _scrollController,
      fixedCrossAxisCount: fixedCount > 0 ? fixedCount : null,
      hasMore: _hasMore,
      loadMoreIndicator: _buildLoadMoreIndicator(),
      itemBuilder: (g) => _entranceWrap(
        _items.indexOf(g),
        GameListItem(
          gridLayout: layout,
          game: g,
          onTap: () => _onGameTap(g),
        ),
      ),
    );
  }

  Widget _buildLoadMoreIndicator() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: _isLoading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Theme.of(context).colorScheme.primary))
            : Text('没有更多了'.tr,
                style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.3))),
      ),
    );
  }

  Widget _buildListCard(Game game) {
    final colors = Theme.of(context).colorScheme;
    final showTitle = context.read<AppProvider>().showGameTitle;
    final showRating = context.read<AppProvider>().showGameRating;
    final showProgress = context.read<AppProvider>().showGameProgress;
    final progress = context.read<AppProvider>().gameProgressSummary(game.id);
    final titleAlign = context.read<AppProvider>().gameCardTitleAlign;
    final ratingAlign = context.read<AppProvider>().gameCardRatingAlign;
    final titleAlignment = switch (titleAlign) {
      1 => Alignment.center,
      2 => Alignment.centerRight,
      _ => Alignment.centerLeft,
    };
    final ratingAlignment = switch (ratingAlign) {
      1 => Alignment.center,
      2 => Alignment.centerRight,
      _ => Alignment.centerLeft,
    };
    return GestureDetector(
      onTap: () => _onGameTap(game),
      onLongPress: () => _showDeleteDialog(context, game),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Container(
            width: 48,
            height: 64,
            decoration: BoxDecoration(
                color: colors.outlineVariant,
                borderRadius: BorderRadius.circular(6)),
            clipBehavior: Clip.antiAlias,
            child: game.coverPath != null && game.coverPath!.isNotEmpty
                ? FadeInLocalImage(
                    path: game.coverPath,
                    fit: BoxFit.cover,
                    errorWidget: TitleCoverPlaceholder(
                      title: game.title,
                      backgroundColor: colors.surfaceContainerHighest,
                      textColor: colors.onSurface.withValues(alpha: 0.55),
                      fontSize: 10,
                    ))
                : TitleCoverPlaceholder(
                    title: game.title,
                    backgroundColor: colors.surfaceContainerHighest,
                    textColor: colors.onSurface.withValues(alpha: 0.55),
                    fontSize: 10,
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                if (showTitle)
                  Align(
                    alignment: titleAlignment,
                    child: Text(game.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface)),
                  ),
                SizedBox(height: showTitle ? 3 : 0),
                Text(_buildSubtitle(game),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurface.withValues(alpha: 0.35))),
                if (showProgress && progress != null && progress.total > 0) ...[
                  const SizedBox(height: 4),
                  MediaProgressBar(
                    summary: progress,
                  ),
                ],
                if (showRating) ...[
                  const SizedBox(height: 6),
                  if (game.rating != null)
                    Align(
                      alignment: ratingAlignment,
                      child: AnimatedStarRating(
                          rating: game.rating!,
                          starSize: 12,
                          showNumber: true,
                          alignment: ratingAlignment),
                    )
                  else
                    const SizedBox(height: 14),
                ],
              ])),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right,
              color: colors.onSurface.withValues(alpha: 0.2), size: 20),
        ]),
      ),
    );
  }

  String _buildSubtitle(Game game) {
    final parts = <String>[];
    if (game.platforms.isNotEmpty) parts.add(game.platforms.take(2).join('、'));
    if (game.genres.isNotEmpty) parts.add(game.genres.take(2).join('、'));
    if (game.playTimeHours > 0 || game.playTimeMinutes > 0) {
      parts.add(
          '{h}时{m}分'.trf({'h': game.playTimeHours, 'm': game.playTimeMinutes}));
    }
    return parts.join(' · ');
  }

  Widget _buildCoverCardView() {
    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      itemCount: _items.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= _items.length) return _buildLoadMoreIndicator();
        return _entranceWrap(index, _buildCoverCard(_items[index]));
      },
    );
  }

  Widget _buildCoverCard(Game game) {
    final colors = Theme.of(context).colorScheme;
    final showTitle = context.read<AppProvider>().showGameTitle;
    final showRating = context.read<AppProvider>().showGameRating;
    final showProgress = context.read<AppProvider>().showGameProgress;
    final progress = context.read<AppProvider>().gameProgressSummary(game.id);
    final titleAlign = context.read<AppProvider>().gameCardTitleAlign;
    final ratingAlign = context.read<AppProvider>().gameCardRatingAlign;
    final titleAlignment = switch (titleAlign) {
      1 => Alignment.center,
      2 => Alignment.centerRight,
      _ => Alignment.centerLeft,
    };
    final ratingAlignment = switch (ratingAlign) {
      1 => Alignment.center,
      2 => Alignment.centerRight,
      _ => Alignment.centerLeft,
    };
    return GestureDetector(
      onTap: () => _onGameTap(game),
      onLongPress: () => _showDeleteDialog(context, game),
      child: Container(
        height: 200,
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: colors.surfaceContainerHigh,
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(fit: StackFit.expand, children: [
          if (game.coverPath != null && game.coverPath!.isNotEmpty)
            FadeInLocalImage(
              path: game.coverPath,
              fit: BoxFit.cover,
              errorWidget: TitleCoverPlaceholder(
                title: game.title,
                backgroundColor: colors.surfaceContainerHighest,
                textColor: colors.onSurface.withValues(alpha: 0.55),
                fontSize: 24,
              ),
            )
          else
            TitleCoverPlaceholder(
              title: game.title,
              backgroundColor: colors.surfaceContainerHighest,
              textColor: colors.onSurface.withValues(alpha: 0.55),
              fontSize: 24,
            ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.75)
                  ],
                  stops: const [0.4, 1.0],
                ),
              ),
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 14,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showTitle) ...[
                    Align(
                      alignment: titleAlignment,
                      child: Text(game.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: Colors.white)),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(_buildSubtitle(game),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.7))),
                  if (showProgress &&
                      progress != null &&
                      progress.total > 0) ...[
                    const SizedBox(height: 4),
                    MediaProgressBar(
                        summary: progress,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ],
                  if (showRating && game.rating != null) ...[
                    const SizedBox(height: 4),
                    Align(
                      alignment: ratingAlignment,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.star_rounded,
                            size: 16, color: Colors.amber.shade400),
                        const SizedBox(width: 2),
                        Text(game.rating!.toStringAsFixed(1),
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.white)),
                      ]),
                    ),
                  ],
                ]),
          ),
        ]),
      ),
    );
  }

  Widget _buildCoverCardSkeleton() {
    final colors = Theme.of(context).colorScheme;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      itemCount: 4,
      itemBuilder: (_, __) => Container(
        height: 200,
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }

  void _showDeleteDialog(BuildContext context, Game game) {
    final colors = Theme.of(context).colorScheme;
    appDialog(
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
        content: Text('确定要删除《{title}》吗？删除后可在回收站恢复。'.trf({'title': game.title}),
            style: TextStyle(
                fontSize: 14,
                color: colors.onSurface.withValues(alpha: 0.6),
                height: 1.5)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('取消'.tr,
                  style: TextStyle(
                      color: colors.onSurface.withValues(alpha: 0.6)))),
          ElevatedButton(
            onPressed: () async {
              await context.read<AppProvider>().removeGame(game.id);
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              if (mounted) _loadFirst();
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
            child: Text('删除'.tr),
          ),
        ],
        actionsPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }

  Widget _buildSkeleton(int layoutStyle) {
    if (layoutStyle == 1) return _buildListSkeleton();
    if (layoutStyle == 2) return _buildCoverCardSkeleton();
    return const GameSkeletonGrid();
  }

  Widget _buildListSkeleton() {
    final colors = Theme.of(context).colorScheme;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
      itemCount: 6,
      itemBuilder: (_, __) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12)),
        child: const Row(children: [
          ShimmerSkeleton(width: 48, height: 64, borderRadius: 6),
          SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                ShimmerSkeleton(width: 160, height: 16),
                SizedBox(height: 6),
                ShimmerSkeleton(width: 100, height: 12),
                SizedBox(height: 6),
                ShimmerSkeleton(width: 70, height: 12),
              ])),
          SizedBox(width: 8),
          ShimmerSkeleton(width: 20, height: 20, borderRadius: 10),
        ]),
      ),
    );
  }

  Widget _buildErrorState() {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 120),
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.cloud_off_rounded,
              size: 48, color: colors.onSurface.withValues(alpha: 0.25)),
          const SizedBox(height: 16),
          Text('加载失败，请检查网络'.tr,
              style: TextStyle(
                  fontSize: 14,
                  color: colors.onSurface.withValues(alpha: 0.45))),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: _loadFirst,
            child: Text('重试'.tr),
          ),
        ]),
      ),
    );
  }

  Widget _buildEmptyState() {
    final statusText = widget.mode == 1
        ? ''
        : StatusLabels.label(
            'game', StatusLabels.visibleKeys('game')[widget.index]);
    return EmptyState(
      image: 'assets/png_notion/game_empty.png',
      message: widget.mode == 1
          ? '暂无游戏'.tr
          : '暂无{status}的游戏'.trf({'status': statusText}),
      actionLabel: '添加游戏',
      onAction: () => Navigator.pushNamed(context, '/game-form'),
    );
  }
}
