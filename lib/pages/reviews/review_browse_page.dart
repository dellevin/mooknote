import 'package:flutter/material.dart';
import '../../utils/markdown_utils.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import '../../l10n/app_strings.dart';
import '../../models/data_models.dart';
import '../../providers/app_provider.dart';
import '../../utils/toast_util.dart';
import '../../utils/user_prefs.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/edit_sheets.dart';
import '../../widgets/image_grid_editor.dart';
import '../../widgets/app_back_button.dart';
import '../book/book_detail_page.dart';
import '../movies/movie_detail_page.dart';

/// 影评 / 书评 / 书摘的全局浏览类型
enum ReviewBrowseKind { movieReview, bookReview, bookExcerpt }

/// 全局影评/书评/书摘浏览页：聚合全部记录，瀑布流与列表两种布局可切换
class ReviewBrowsePage extends StatefulWidget {
  final ReviewBrowseKind kind;

  const ReviewBrowsePage({super.key, required this.kind});

  @override
  State<ReviewBrowsePage> createState() => _ReviewBrowsePageState();
}

/// 统一展示条目，屏蔽三类模型的字段差异
class _ReviewItem {
  final String workId;
  final String workTitle;
  final String content;
  final DateTime date;
  final List<String> images;
  final int? reviewType; // 1 短评 / 2 长评；书摘为 null
  final String reviewer;
  final String source;
  final String chapter;
  final String comment;

  const _ReviewItem({
    required this.workId,
    required this.workTitle,
    required this.content,
    required this.date,
    this.images = const [],
    this.reviewType,
    this.reviewer = '',
    this.source = '',
    this.chapter = '',
    this.comment = '',
  });
}

class _ReviewBrowsePageState extends State<ReviewBrowsePage> {
  bool _isLoading = true;
  bool _loadError = false;
  List<_ReviewItem> _items = [];
  // 云模式下影评关联的影视全量列表（标题映射 + 点击跳转用，内存首页分片不完整）
  List<Movie> _cloudMovies = const [];
  // 云模式下书评/书摘关联的书籍全量列表（同上）
  List<Book> _cloudBooks = const [];
  late int _layoutStyle; // 0 瀑布流，1 列表

  bool _isSearching = false;
  String _keyword = '';
  DateTimeRange? _dateRange;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<_ReviewItem> get _filteredItems {
    final kw = _keyword.toLowerCase();
    return _items.where((it) {
      final matchesKeyword = kw.isEmpty ||
          it.workTitle.toLowerCase().contains(kw) ||
          it.content.toLowerCase().contains(kw) ||
          it.reviewer.toLowerCase().contains(kw) ||
          it.source.toLowerCase().contains(kw) ||
          it.chapter.toLowerCase().contains(kw) ||
          it.comment.toLowerCase().contains(kw);
      if (!matchesKeyword || _dateRange == null) return matchesKeyword;

      final date = DateTime(it.date.year, it.date.month, it.date.day);
      return !date.isBefore(_dateRange!.start) && !date.isAfter(_dateRange!.end);
    }).toList();
  }

  String get _title => switch (widget.kind) {
        ReviewBrowseKind.movieReview => '影评'.tr,
        ReviewBrowseKind.bookReview => '书评'.tr,
        ReviewBrowseKind.bookExcerpt => '书摘'.tr,
      };

  String get _emptyText => switch (widget.kind) {
        ReviewBrowseKind.movieReview => '暂无影评'.tr,
        ReviewBrowseKind.bookReview => '暂无书评'.tr,
        ReviewBrowseKind.bookExcerpt => '暂无书摘'.tr,
      };

  IconData get _emptyIcon => switch (widget.kind) {
        ReviewBrowseKind.movieReview => Icons.rate_review_outlined,
        ReviewBrowseKind.bookReview => Icons.menu_book_outlined,
        ReviewBrowseKind.bookExcerpt => Icons.format_quote_outlined,
      };

  @override
  void initState() {
    super.initState();
    _layoutStyle = UserPrefs().reviewBrowseLayoutStyle;
    _loadItems();
  }

  Future<void> _loadItems() async {
    setState(() {
      _isLoading = true;
      _loadError = false;
    });
    final provider = context.read<AppProvider>();
    try {
      final List<_ReviewItem> items;
      switch (widget.kind) {
        case ReviewBrowseKind.movieReview:
          final List<Movie> movies;
          final List<MovieReview> reviews;
          if (provider.isCloudMovieMode) {
            // 云模式：影评与影视均走服务端全量接口，不读本地库与内存分片
            movies = await provider.cloudAllMovies();
            reviews = await provider.cloudAllMovieReviews();
            _cloudMovies = movies;
          } else {
            movies = provider.movies;
            reviews = await provider.getAllMovieReviews();
          }
          final movieTitle = {for (final m in movies) m.id: m.title};
          items = reviews
              .map((r) => _ReviewItem(
                    workId: r.movieId,
                    workTitle: movieTitle[r.movieId] ?? '',
                    content: r.content,
                    date: r.reviewDate ?? r.createdAt,
                    images: r.images,
                    reviewType: r.reviewType,
                    reviewer: r.reviewer,
                    source: r.source,
                  ))
              .toList();
      case ReviewBrowseKind.bookReview:
        final List<Book> books;
        if (provider.isCloudBookMode) {
          // 云模式：书评与书籍均走服务端全量接口，不读内存首页分片
          books = await provider.cloudAllBooks();
          _cloudBooks = books;
        } else {
          books = provider.books;
        }
        final bookTitle = {for (final b in books) b.id: b.title};
        items = (await provider.getAllBookReviews())
            .map((r) => _ReviewItem(
                  workId: r.bookId,
                  workTitle: bookTitle[r.bookId] ?? '',
                  content: r.content,
                  date: r.reviewDate ?? r.createdAt,
                  images: r.images,
                  reviewType: r.reviewType,
                  reviewer: r.reviewer,
                  source: r.source,
                ))
            .toList();
        case ReviewBrowseKind.bookExcerpt:
          final List<Book> books;
          if (provider.isCloudBookMode) {
            books = await provider.cloudAllBooks();
            _cloudBooks = books;
          } else {
            books = provider.books;
          }
          final bookTitle = {for (final b in books) b.id: b.title};
          items = (await provider.getAllBookExcerpts())
              .map((e) => _ReviewItem(
                    workId: e.bookId,
                    workTitle: bookTitle[e.bookId] ?? '',
                    content: e.content,
                    date: e.createdAt,
                    chapter: e.chapter,
                    comment: e.comment,
                  ))
              .toList();
      }
      if (!mounted) return;
      setState(() {
        _items = items;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = true;
      });
    }
  }

  Future<void> _pickDateRange() async {
    var start = _dateRange?.start;
    var end = _dateRange?.end;
    final colors = Theme.of(context).colorScheme;
    final result = await appModalBottomSheet<Map<String, DateTime>>(
      context: context,
      backgroundColor: colors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          Widget dateRow(String label, DateTime? date, VoidCallback onTap, VoidCallback onClear) {
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              title: Text(label,
                  style: TextStyle(fontSize: 14, color: colors.onSurface.withValues(alpha: 0.6))),
              subtitle: Text(
                date == null ? '点击选择'.tr : _formatDate(date),
                style: TextStyle(
                  fontSize: 15,
                  color: date == null ? colors.onSurface.withValues(alpha: 0.3) : colors.onSurface,
                ),
              ),
              trailing: date == null
                  ? Icon(Icons.chevron_right, color: colors.onSurface.withValues(alpha: 0.3))
                  : IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      color: colors.onSurface.withValues(alpha: 0.4),
                      tooltip: '清除'.tr,
                      onPressed: onClear,
                    ),
              onTap: onTap,
            );
          }

          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(top: 12, bottom: 4),
                    decoration: BoxDecoration(
                      color: colors.onSurface.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('筛选日期'.tr,
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface)),
                      ),
                      TextButton(
                        onPressed: () {
                          if (start == null || end == null) {
                            ToastUtil.show(sheetContext, '请选择开始和结束日期'.tr);
                            return;
                          }
                          Navigator.pop(sheetContext, {'start': start!, 'end': end!});
                        },
                        child: Text('确定'.tr,
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: colors.primary)),
                      ),
                    ],
                  ),
                ),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      dateRow('开始日期'.tr, start, () async {
                        final picked = await showDatePickerSheet(
                          context: sheetContext,
                          title: '开始日期'.tr,
                          initial: start,
                          firstDate: DateTime(1900),
                          lastDate: end ?? DateTime(2100, 12, 31),
                        );
                        if (picked != null) setSheetState(() => start = picked);
                      }, () => setSheetState(() => start = null)),
                      Divider(
                        height: 0.5,
                        thickness: 0.5,
                        indent: 20,
                        color: colors.outlineVariant.withValues(alpha: 0.3),
                      ),
                      dateRow('结束日期'.tr, end, () async {
                        final picked = await showDatePickerSheet(
                          context: sheetContext,
                          title: '结束日期'.tr,
                          initial: end,
                          firstDate: start ?? DateTime(1900),
                          lastDate: DateTime(2100, 12, 31),
                        );
                        if (picked != null) setSheetState(() => end = picked);
                      }, () => setSheetState(() => end = null)),
                    ],
                  ),
                ),
                if (start != null || end != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                        label: Text('清除筛选'.tr),
                        onPressed: () => Navigator.pop(sheetContext, <String, DateTime>{}),
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 12),
              ],
            ),
          );
        },
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _dateRange = result.isEmpty
          ? null
          : DateTimeRange(start: result['start']!, end: result['end']!);
    });
  }

  Future<void> _showLayoutSheet() async {
    final colors = Theme.of(context).colorScheme;
    final options = <(int, IconData, String)>[
      (0, Icons.grid_view_rounded, '瀑布流'.tr),
      (1, Icons.view_agenda_rounded, '列表'.tr),
    ];
    // 样式对齐片单页的显示方式弹层：拖拽条 + 分组圆角容器 + 图标色块 + 勾选
    await appModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) {
        return SafeArea(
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
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: colors.onSurface),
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
                    for (var i = 0; i < options.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 0.5,
                          thickness: 0.5,
                          indent: 56,
                          color: colors.outlineVariant.withValues(alpha: 0.3),
                        ),
                      _buildLayoutOption(sheetContext, options[i], colors),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLayoutOption(
    BuildContext sheetContext,
    (int, IconData, String) opt,
    ColorScheme colors,
  ) {
    final selected = _layoutStyle == opt.$1;
    return InkWell(
      onTap: () async {
        final navigator = Navigator.of(sheetContext);
        await UserPrefs().setReviewBrowseLayoutStyle(opt.$1);
        if (!mounted) return;
        setState(() => _layoutStyle = opt.$1);
        navigator.pop();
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
              child: Icon(opt.$2, size: 17, color: colors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                opt.$3,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: colors.onSurface,
                ),
              ),
            ),
            if (selected) Icon(Icons.check_rounded, size: 19, color: colors.primary),
          ],
        ),
      ),
    );
  }

  void _openWork(_ReviewItem item) {
    final provider = context.read<AppProvider>();
    if (widget.kind == ReviewBrowseKind.movieReview) {
      final source = provider.isCloudMovieMode ? _cloudMovies : provider.movies;
      final movie = source.where((m) => m.id == item.workId).firstOrNull;
      if (movie == null) {
        ToastUtil.show(context, '关联作品已删除'.tr);
        return;
      }
      Navigator.push(context, MaterialPageRoute(builder: (_) => MovieDetailPage(movie: movie)));
    } else {
      final source = provider.isCloudBookMode ? _cloudBooks : provider.books;
      final book = source.where((b) => b.id == item.workId).firstOrNull;
      if (book == null) {
        ToastUtil.show(context, '关联作品已删除'.tr);
        return;
      }
      Navigator.push(context, MaterialPageRoute(builder: (_) => BookDetailPage(book: book)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final filtered = _filteredItems;
    // 展开后的搜索框宽度：为返回键、布局按钮和边距预留空间
    final searchWidth = (MediaQuery.of(context).size.width - 132).clamp(180.0, 320.0);
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(_title),
        actions: [
          // 搜索按钮向左展开为药丸输入框（AnimatedSize 右对齐生长）
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.centerRight,
            child: _isSearching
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
                        Icon(Icons.search, size: 19, color: colors.onSurface.withValues(alpha: 0.4)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            autofocus: true,
                            cursorColor: colors.primary,
                            style: TextStyle(color: colors.onSurface, fontSize: 14),
                            decoration: InputDecoration(
                              hintText: '搜索内容、作品或评论人'.tr,
                              hintStyle: TextStyle(
                                  fontSize: 13, color: colors.onSurface.withValues(alpha: 0.35)),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(vertical: 10),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              disabledBorder: InputBorder.none,
                              errorBorder: InputBorder.none,
                              focusedErrorBorder: InputBorder.none,
                              filled: false,
                            ),
                            onChanged: (v) => setState(() => _keyword = v),
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            _searchCtrl.clear();
                            FocusManager.instance.primaryFocus?.unfocus();
                            setState(() {
                              _keyword = '';
                              _isSearching = false;
                            });
                          },
                          child: Icon(Icons.close,
                              size: 17, color: colors.onSurface.withValues(alpha: 0.45)),
                        ),
                      ],
                    ),
                  )
                : IconButton(
                    icon: const Icon(Icons.search),
                    tooltip: '搜索'.tr,
                    onPressed: () => setState(() => _isSearching = true),
                  ),
          ),
          // 搜索展开时隐藏筛选和布局按钮，避免窄屏溢出
          if (!_isSearching && widget.kind != ReviewBrowseKind.bookExcerpt)
            IconButton(
              icon: Icon(_dateRange == null ? Icons.date_range_outlined : Icons.date_range),
              color: _dateRange == null ? null : colors.primary,
              tooltip: '筛选日期'.tr,
              onPressed: _pickDateRange,
            ),
          if (!_isSearching)
            IconButton(
              icon: const Icon(Icons.more_vert),
              tooltip: '显示方式'.tr,
              onPressed: _showLayoutSheet,
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: _buildBody(colors, filtered),
    );
  }

  Widget _buildBody(ColorScheme colors, List<_ReviewItem> filtered) {
    if (_isLoading) {
      return Center(child: CircularProgressIndicator(strokeWidth: 2, color: colors.primary));
    }
    if (_loadError) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded,
                size: 48, color: colors.onSurface.withValues(alpha: 0.25)),
            const SizedBox(height: 16),
            Text(
              '加载失败，请检查网络'.tr,
              style: TextStyle(fontSize: 13, color: colors.onSurface.withValues(alpha: 0.4)),
            ),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: _loadItems, child: Text('重试'.tr)),
          ],
        ),
      );
    }
    final emptyState = filtered.isEmpty ? _buildEmptyState(colors) : null;
    final content = emptyState ??
        (_layoutStyle == 0 ? _buildMasonry(colors, filtered) : _buildList(colors, filtered));
    if (UserPrefs().cloudMovieMode && widget.kind == ReviewBrowseKind.movieReview) {
      // 空态本身不可滚动，包一层可滚动 ListView 才能下拉刷新
      final refreshChild = emptyState != null
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [SizedBox(height: 400, child: emptyState)],
            )
          : content;
      return RefreshIndicator(onRefresh: _loadItems, child: refreshChild);
    }
    return content;
  }

  Widget _buildEmptyState(ColorScheme colors) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(_emptyIcon, size: 40, color: colors.onSurface.withValues(alpha: 0.25)),
          ),
          const SizedBox(height: 20),
          Text(
            _keyword.isNotEmpty || _dateRange != null ? '未找到匹配的内容'.tr : _emptyText,
            style: TextStyle(fontSize: 16, color: colors.onSurface.withValues(alpha: 0.4)),
          ),
        ],
      ),
    );
  }

  Widget _buildMasonry(ColorScheme colors, List<_ReviewItem> items) {
    final columns = MediaQuery.of(context).size.width >= 900 ? 3 : 2;
    return MasonryGridView.count(
      crossAxisCount: columns,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      itemBuilder: (context, index) => _buildCard(items[index], colors, isList: false),
    );
  }

  Widget _buildList(ColorScheme colors, List<_ReviewItem> items) {
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) => _buildCard(items[index], colors, isList: true),
    );
  }

  Widget _buildCard(_ReviewItem item, ColorScheme colors, {required bool isList}) {
    final isExcerpt = widget.kind == ReviewBrowseKind.bookExcerpt;
    final contentMaxLines = isExcerpt
        ? (isList ? 10 : 8)
        : item.reviewType == 1
            ? (isList ? 6 : 4)
            : (isList ? 12 : 8);

    return InkWell(
      onTap: () => _openWork(item),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 所属作品
            Row(
              children: [
                SvgPicture.asset(
                  widget.kind == ReviewBrowseKind.movieReview
                      ? 'assets/svg/ying_shi.svg'
                      : 'assets/svg/shu_ji.svg',
                  width: 13,
                  height: 13,
                  colorFilter: ColorFilter.mode(
                    colors.onSurface.withValues(alpha: 0.4),
                    BlendMode.srcIn,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    item.workTitle.isEmpty ? '关联作品已删除'.tr : item.workTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: colors.onSurface.withValues(alpha: 0.45)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (!isExcerpt) ...[
              // 短评/长评标签
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: item.reviewType == 1 ? colors.surface : colors.primary,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  (item.reviewType == 1 ? '短评' : '长评').tr,
                  style: TextStyle(
                    fontSize: 10,
                    color: item.reviewType == 1
                        ? colors.onSurface.withValues(alpha: 0.6)
                        : colors.onPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ] else if (item.chapter.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  item.chapter,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: colors.onSurface.withValues(alpha: 0.6)),
                ),
              ),
              const SizedBox(height: 8),
            ],
            // 正文
            Text(
              markdownToPlainText(item.content),
              maxLines: contentMaxLines,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: colors.onSurface,
                fontStyle: isExcerpt ? FontStyle.italic : FontStyle.normal,
              ),
            ),
            // 书摘感悟
            if (isExcerpt && item.comment.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                item.comment,
                maxLines: isList ? 6 : 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, height: 1.5, color: colors.onSurface.withValues(alpha: 0.55)),
              ),
            ],
            // 图片
            if (item.images.isNotEmpty) ...[
              const SizedBox(height: 10),
              ReviewImageThumb(images: item.images),
            ],
            const SizedBox(height: 12),
            // 底部信息
            Row(
              children: [
                if (item.reviewer.isNotEmpty)
                  Expanded(
                    child: Text(
                      item.reviewer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: colors.onSurface.withValues(alpha: 0.6)),
                    ),
                  ),
                if (item.source.isNotEmpty)
                  Expanded(
                    child: Text(
                      item.source,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: colors.onSurface.withValues(alpha: 0.4)),
                    ),
                  ),
                Text(
                  _formatDate(item.date),
                  style: TextStyle(fontSize: 10, color: colors.onSurface.withValues(alpha: 0.4)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
  }
}
