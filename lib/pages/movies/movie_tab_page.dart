import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/movie_status_bar.dart';
import '../../widgets/movie_category_bar.dart';
import '../../widgets/movie_list_item.dart';
import '../../widgets/year_grid_view.dart';
import '../../widgets/media_poster_grid_layout.dart';
import '../../widgets/animated_star_rating.dart';
import '../../widgets/media_progress_bar.dart';
import '../../widgets/shimmer_skeleton.dart';
import '../../widgets/top_fade_scrim.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/title_cover_placeholder.dart';
import '../../widgets/entrance_slide_up.dart';
import '../../widgets/empty_state.dart';
import '../../utils/responsive.dart';
import '../../utils/toast_util.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/detail_popup.dart';
import 'movie_detail_page.dart';
import '../../l10n/app_strings.dart';
import '../../utils/status_labels.dart';

/// 观影标签页（PageView 分页 + 触底加载），左右滑动丝滑切换
class MovieTabPage extends StatefulWidget {
  const MovieTabPage({super.key});

  @override
  State<MovieTabPage> createState() => _MovieTabPageState();
}

class _MovieTabPageState extends State<MovieTabPage> {
  late PageController _pageController;
  int _currentPage = 0; // PageView 当前页的唯一真源
  final GlobalKey _repaintKey = GlobalKey(); // 点击切换前截取旧页快照
  ui.Image? _switchSnapshot; // 旧页快照：叠在新页上淡出 → 交叉淡化
  int _pendingSwitchTarget = -1; // 切换途中防止重复调度
  int _lastModeSignature = -1; // 编码 wall+displayMode，检测模式切换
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

  int _pageCountFor(AppProvider p) => p.movieWallMode
      ? 1
      : (p.movieDisplayMode == 1
          ? MovieCategoryBar.count
          : StatusLabels.visibleKeys('movie').length);

  int _activeIndexFor(AppProvider p) => p.movieWallMode
      ? 0
      : (p.movieDisplayMode == 1 ? p.movieCategoryIndex : p.movieStatusIndex);

  int _modeSignature(AppProvider p) =>
      (p.movieWallMode ? 1 : 0) * 1000 + (p.movieDisplayMode == 1 ? 1 : 0);

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final isWallMode = provider.movieWallMode;

    return Column(
      children: [
        if (!isWallMode)
          provider.movieDisplayMode == 1
              ? const MovieCategoryBar()
              : (provider.movieStatusBarStyle != 4
                  ? const MovieStatusBar()
                  : const SizedBox.shrink()),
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
    final wall = provider.movieWallMode;
    final isCategory = provider.movieDisplayMode == 1;
    final pageCount = _pageCountFor(provider);
    final mode = wall ? 2 : (isCategory ? 1 : 0);

    // (a) 首次构建作为基线，不当成模式切换
    if (!_modeInitialized) {
      _modeInitialized = true;
      _lastModeSignature = _modeSignature(provider);
    }
    // (b) 模式切换（wall 切换 / displayMode 0<->1）：跳到第 0 页 + 重置索引
    else if (_modeSignature(provider) != _lastModeSignature) {
      _lastModeSignature = _modeSignature(provider);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_pageController.hasClients) return;
        _currentPage = 0;
        if (isCategory) {
          provider.setMovieCategoryIndex(0);
        } else if (!wall) {
          provider.setMovieStatusIndex(0);
        }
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
            itemBuilder: (context, index) => _MovieTabView(
              // 模式切换时全部重建；状态模式额外带上状态 key，使自定义排序导致
              // index 对应的状态变化时子页重建并重新加载，避免标签与数据错位
              key: ValueKey(mode == 0
                  ? '0-$index-${StatusLabels.visibleKeys('movie')[index]}'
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
    final wall = provider.movieWallMode;
    final isCategory = provider.movieDisplayMode == 1;
    final cur = wall
        ? 0
        : (isCategory
            ? provider.movieCategoryIndex
            : provider.movieStatusIndex);
    // 回显守卫：仅在真实拖动导致索引变化时推送，避免死循环
    if (cur != index) {
      if (isCategory) {
        provider.setMovieCategoryIndex(index);
      } else if (!wall) {
        provider.setMovieStatusIndex(index);
      }
    }
  }
}

/// 单页：独立持有列表数据、滚动与分页状态，滑走再滑回保留状态
class _MovieTabView extends StatefulWidget {
  final int index; // 0..pageCount-1
  final int mode; // 0=status, 1=category, 2=wall
  const _MovieTabView({super.key, required this.index, required this.mode});

  @override
  State<_MovieTabView> createState() => _MovieTabViewState();
}

class _MovieTabViewState extends State<_MovieTabView>
    with AutomaticKeepAliveClientMixin {
  final List<Movie> _items = [];
  bool _hasMore = true;
  bool _isLoading = false;
  bool _loadError = false; // 首屏请求失败（云模式网络/鉴权异常），展示错误+重试
  int _offset = 0;
  bool _initialized = false;
  late ScrollController _scrollController;
  int _lastScrollSignal = 0;
  int _lastEditRefreshCounter = 0;
  int _prevMovieCount = -1;
  int _prevSortMode = -1;
  bool _lastShowProgress = false;
  AppProvider? _provider;

  /// 入场动画：仅首屏批次播放，_entranceSeen 保证滚动回收重建不重播
  int _entranceBatchCount = 0;
  final Set<int> _entranceSeen = {};
  int _entranceGeneration = 0;
  bool? _wasTabActive;

  String? get _status =>
      widget.mode == 0 ? StatusLabels.visibleKeys('movie')[widget.index] : null;
  String? get _category =>
      widget.mode == 1 ? MovieCategoryBar.categoryValue(widget.index) : null;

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
      _prevMovieCount = p.movieTotal;
      _prevSortMode = UserPrefs().effectiveMovieSortMode;
      _lastShowProgress = p.showMovieProgress;
      p.addListener(_onDataChanged);
      _wasTabActive = p.mainTabIndex == 0;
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

    if (p.showMovieProgress != _lastShowProgress) {
      _lastShowProgress = p.showMovieProgress;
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

    // 就地编辑：更新本页匹配项，不重置分页
    if (p.editRefreshCounter > _lastEditRefreshCounter &&
        p.lastEditedItemId != null) {
      _lastEditRefreshCounter = p.editRefreshCounter;
      _prevMovieCount = p.movieTotal;
      final id = p.lastEditedItemId!;
      final i = _items.indexWhere((m) => m.id == id);
      final u = p.movies.where((m) => m.id == id).firstOrNull;
      final belongs = u != null &&
          (_status == null || u.status == _status) &&
          (_category == null || u.category == _category);
      if (i != -1) {
        if (!belongs) {
          // 状态/分类被改走或条目已删除：移出本页
          setState(() {
            _items.removeAt(i);
            _offset = (_offset - 1).clamp(0, _offset);
          });
        } else {
          setState(() => _items[i] = u);
        }
      } else if (belongs) {
        // 编辑后归入本页：重新拉取以保证位置与分页正确
        _loadFirst();
      }
      return;
    }

    // 排序/数量变化才重新拉取（布局变化由 context.select 原地重渲染）
    final sortChanged = UserPrefs().effectiveMovieSortMode != _prevSortMode;
    final countChanged = p.movieTotal != _prevMovieCount;
    if (sortChanged || countChanged) {
      _prevSortMode = UserPrefs().effectiveMovieSortMode;
      _prevMovieCount = p.movieTotal;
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

  Future<void> _loadProgressFor(Iterable<Movie> items) async {
    final provider = context.read<AppProvider>();
    if (!provider.showMovieProgress) return;
    try {
      await provider.loadMovieProgressSummaries(items.map((item) => item.id));
    } catch (e) {
      debugPrint('[MovieTab] 分集进度加载失败: $e');
    }
  }

  Future<void> _loadFirst() async {
    final seq = ++_loadSeq;
    final provider = context.read<AppProvider>();
    final sortMode = UserPrefs().effectiveMovieSortMode;
    _initialized = true;
    setState(() {
      _isLoading = true;
      _loadError = false;
      _offset = 0;
      _hasMore = true;
    });
    try {
      final list = await provider.loadMoviesPaged(
          status: _status,
          category: _category,
          offset: 0,
          sortMode: sortMode,
          limit: AppProvider.firstPageSize);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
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
      debugPrint('[MovieTab] 首屏加载失败: $e');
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
    final sortMode = UserPrefs().effectiveMovieSortMode;
    try {
      final list = await provider.loadMoviesPaged(
          status: _status,
          category: _category,
          offset: _offset,
          sortMode: sortMode);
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
      debugPrint('[MovieTab] 分页加载失败: $e');
      if (!mounted || seq != _loadSeq) return;
      // 保留 _hasMore，滚动可再次触发；云模式下给出可见提示
      if (context.read<AppProvider>().isCloudMovieMode) {
        ToastUtil.show(context, '加载失败，请检查网络'.tr);
      }
      setState(() => _isLoading = false);
    }
  }

  Future<void> _refresh() async {
    final provider = context.read<AppProvider>();
    await provider.loadMovies();
    await _loadFirst();
  }

  void _onMovieTap(Movie movie) {
    if (Breakpoint.isTablet(context)) {
      showDetailPopup(context, MovieDetailPage(movie: movie, embedded: true));
    } else {
      Navigator.pushNamed(context, '/movie-detail', arguments: movie);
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
    final active = context.read<AppProvider>().mainTabIndex == 0;
    if (active && _wasTabActive == false) _replayEntrance();
    _wasTabActive = active;
  }

  /// 切回影视 Tab：当前条目重播一次上飞入场动画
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
        context.select<AppProvider, int>((p) => p.movieLayoutStyle);
    context.select<AppProvider, bool>((p) => p.showMovieTitle);
    context.select<AppProvider, bool>((p) => p.showMovieRating);
    context.select<AppProvider, bool>((p) => p.showMovieProgress);
    context.select<AppProvider, int>((p) => p.movieProgressRevision);
    context.select<AppProvider, int>((p) => p.movieCardTitleAlign);
    context.select<AppProvider, int>((p) => p.movieCardRatingAlign);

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
      showTitle: context.select<AppProvider, bool>((p) => p.showMovieTitle),
      showRating: context.select<AppProvider, bool>((p) => p.showMovieRating),
      showProgress: context.select<AppProvider, bool>((p) => p.showMovieProgress),
    );
  }

  Widget _buildGridView() {
    final layout = _posterGridLayout();
    return LayoutBuilder(
      builder: (context, constraints) {
        final fixedCount =
            context.select<AppProvider, int>((p) => p.movieGridCount);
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
              MovieListItem(
                gridLayout: layout,
                movie: item,
                onTap: () => _onMovieTap(item),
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

  /// 年份网格：按所选年份依据（上映/观看）倒序分段，无年份归入"其他"
  Widget _buildYearGridView() {
    final layout = _posterGridLayout();
    final fixedCount =
        context.select<AppProvider, int>((p) => p.movieGridCount);
    final byWatchYear = UserPrefs().movieYearGridBasis == 1;
    return YearGridView<Movie>(
      itemExtentBuilder: layout.itemExtent,
      items: _items,
      yearOf: (m) => byWatchYear ? m.watchDate?.year : m.releaseDate?.year,
      controller: _scrollController,
      fixedCrossAxisCount: fixedCount > 0 ? fixedCount : null,
      hasMore: _hasMore,
      loadMoreIndicator: _buildLoadMoreIndicator(),
      itemBuilder: (m) => _entranceWrap(
        _items.indexOf(m),
        MovieListItem(
          gridLayout: layout,
          movie: m,
          onTap: () => _onMovieTap(m),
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

  Widget _buildListCard(Movie movie) {
    final colors = Theme.of(context).colorScheme;
    final showTitle = context.read<AppProvider>().showMovieTitle;
    final showRating = context.read<AppProvider>().showMovieRating;
    final showProgress = context.read<AppProvider>().showMovieProgress;
    final progress = context.read<AppProvider>().movieProgressSummary(movie.id);
    final titleAlign = context.read<AppProvider>().movieCardTitleAlign;
    final ratingAlign = context.read<AppProvider>().movieCardRatingAlign;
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
      onTap: () => _onMovieTap(movie),
      onLongPress: () => _showDeleteDialog(context, movie),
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
            child: movie.posterPath != null && movie.posterPath!.isNotEmpty
                ? FadeInLocalImage(
                    path: movie.posterPath,
                    fit: BoxFit.cover,
                    errorWidget: TitleCoverPlaceholder(
                      title: movie.title,
                      backgroundColor: colors.surfaceContainerHighest,
                      textColor: colors.onSurface.withValues(alpha: 0.55),
                      fontSize: 10,
                    ))
                : TitleCoverPlaceholder(
                    title: movie.title,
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
                    child: Text(movie.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface)),
                  ),
                ...[
                  SizedBox(height: showTitle ? 3 : 0),
                  Text(_buildSubtitle(movie),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurface.withValues(alpha: 0.35))),
                ],
                if (showProgress && progress != null && progress.total > 0) ...[
                  const SizedBox(height: 4),
                  MediaProgressBar(
                    summary: progress,
                  ),
                ],
                if (showRating) ...[
                  const SizedBox(height: 6),
                  if (movie.rating != null)
                    Align(
                      alignment: ratingAlignment,
                      child: AnimatedStarRating(
                          rating: movie.rating!,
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

  String _buildSubtitle(Movie movie) {
    final parts = <String>[];
    if (movie.directors.isNotEmpty) parts.add(movie.directors.first);
    if (movie.actors.isNotEmpty) parts.add(movie.actors.take(2).join('、'));
    if (movie.genres.isNotEmpty) parts.add(movie.genres.take(2).join('、'));
    return parts.join(' · ');
  }

  // ─── 大图卡片样式 ───────────────────────────────────────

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

  Widget _buildCoverCard(Movie movie) {
    final colors = Theme.of(context).colorScheme;
    final showTitle = context.read<AppProvider>().showMovieTitle;
    final showRating = context.read<AppProvider>().showMovieRating;
    final showProgress = context.read<AppProvider>().showMovieProgress;
    final progress = context.read<AppProvider>().movieProgressSummary(movie.id);
    final titleAlign = context.read<AppProvider>().movieCardTitleAlign;
    final ratingAlign = context.read<AppProvider>().movieCardRatingAlign;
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
      onTap: () => _onMovieTap(movie),
      onLongPress: () => _showDeleteDialog(context, movie),
      child: Container(
        height: 200,
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: colors.surfaceContainerHigh,
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(fit: StackFit.expand, children: [
          // 海报背景
          if (movie.posterPath != null && movie.posterPath!.isNotEmpty)
            FadeInLocalImage(
              path: movie.posterPath,
              fit: BoxFit.cover,
              errorWidget: TitleCoverPlaceholder(
                title: movie.title,
                backgroundColor: colors.surfaceContainerHighest,
                textColor: colors.onSurface.withValues(alpha: 0.55),
                fontSize: 24,
              ),
            )
          else
            TitleCoverPlaceholder(
              title: movie.title,
              backgroundColor: colors.surfaceContainerHighest,
              textColor: colors.onSurface.withValues(alpha: 0.55),
              fontSize: 24,
            ),
          // 底部渐变遮罩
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
          // 底部信息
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
                      child: Text(movie.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: Colors.white)),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(_buildSubtitle(movie),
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
                  if (showRating && movie.rating != null) ...[
                    const SizedBox(height: 4),
                    Align(
                      alignment: ratingAlignment,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.star_rounded,
                            size: 16, color: Colors.amber.shade400),
                        const SizedBox(width: 2),
                        Text(movie.rating!.toStringAsFixed(1),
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

  void _showDeleteDialog(BuildContext context, Movie movie) {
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
        content: Text('确定要删除《{title}》吗？删除后可在回收站恢复。'.trf({'title': movie.title}),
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
              await context.read<AppProvider>().removeMovie(movie.id);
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
    return const MovieSkeletonGrid();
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
    final String emptyText;
    if (widget.mode == 2) {
      emptyText = '暂无影片'.tr;
    } else if (widget.mode == 1) {
      emptyText =
          '暂无 {x}'.trf({'x': MovieCategoryBar.categoryLabel(widget.index).tr});
    } else {
      emptyText = '暂无 {x} 的影片'.trf({
        'x': StatusLabels.label(
            'movie', StatusLabels.visibleKeys('movie')[widget.index])
      });
    }
    return EmptyState(
      image: 'assets/png_notion/movie_empty.png',
      message: emptyText,
      actionLabel: '添加影视',
      onAction: () => Navigator.pushNamed(context, '/movie-form'),
    );
  }
}
