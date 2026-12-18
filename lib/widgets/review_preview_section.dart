import 'package:flutter/material.dart';
import '../utils/markdown_utils.dart';
import '../utils/user_prefs.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../models/data_models.dart';
import '../l10n/app_strings.dart';
import 'fade_in_local_image.dart';
import '../pages/movies/movie_reviews_page.dart';
import '../pages/movies/movie_review_detail_page.dart';
import '../pages/book/book_reviews_page.dart';
import '../pages/book/book_review_detail_page.dart';
import '../pages/game/game_reviews_page.dart';
import '../pages/game/game_review_detail_page.dart';

/// 详情页统一评价板块：显示数量或指定条数的预览，并提供评价列表入口。
/// 支持影视 / 书籍 / 游戏三种类型；无评价时显示可点击的空状态。
class ReviewPreviewSection extends StatefulWidget {
  final String workId;
  final String workType; // 'movie' / 'book' / 'game'
  final bool showTitle;
  final bool isOverlay;
  final EdgeInsetsGeometry padding;
  final String style;
  final int? previewCount;

  const ReviewPreviewSection({
    super.key,
    required this.workId,
    required this.workType,
    this.showTitle = true,
    this.isOverlay = false,
    this.padding = EdgeInsets.zero,
    this.style = DetailPageModuleStyle.standard,
    this.previewCount,
  });

  @override
  State<ReviewPreviewSection> createState() => _ReviewPreviewSectionState();
}

class _ReviewPreviewSectionState extends State<ReviewPreviewSection> {
  List<dynamic> _reviews = [];
  int _total = 0;
  bool _loaded = false;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ReviewPreviewSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workId != widget.workId ||
        oldWidget.workType != widget.workType) {
      _load();
    }
    if (oldWidget.previewCount != widget.previewCount) {
      _expanded = false;
    }
  }

  Future<void> _load() async {
    final provider = context.read<AppProvider>();
    final List<dynamic> all;
    switch (widget.workType) {
      case 'book':
        all = await provider.getBookReviews(widget.workId);
      case 'game':
        all = await provider.getGameReviews(widget.workId);
      default:
        all = await provider.getMovieReviews(widget.workId);
    }
    if (!mounted) return;
    setState(() {
      _total = all.length;
      _reviews = all;
      _loaded = true;
    });
  }

  String get _title => switch (widget.workType) {
        'book' => '书评',
        'game' => '游戏评价',
        _ => '影评',
      };

  String get _emptyText => switch (widget.workType) {
        'book' => '暂无书评',
        'game' => '暂无游戏评价',
        _ => '暂无影评',
      };

  void _openReviewDetail(dynamic review) {
    final Widget page = switch (widget.workType) {
      'book' => BookReviewDetailPage(
          review: review as BookReview, bookId: widget.workId),
      'game' => GameReviewDetailPage(
          review: review as GameReview, gameId: widget.workId),
      _ => MovieReviewDetailPage(
          review: review as MovieReview, movieId: widget.workId),
    };
    Navigator.push(context, MaterialPageRoute(builder: (_) => page))
        .then((_) => _load());
  }

  void _openAll() {
    final provider = context.read<AppProvider>();
    Widget? page;
    switch (widget.workType) {
      case 'book':
        final book =
            provider.books.where((b) => b.id == widget.workId).firstOrNull;
        if (book != null) page = BookReviewsPage(book: book);
      case 'game':
        final game =
            provider.games.where((g) => g.id == widget.workId).firstOrNull;
        if (game != null) page = GameReviewsPage(game: game);
      default:
        final movie =
            provider.movies.where((m) => m.id == widget.workId).firstOrNull;
        if (movie != null) page = MovieReviewsPage(movie: movie);
    }
    if (page == null) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => page!))
        .then((_) => _load());
  }

  String _formatDate(DateTime date) {
    return '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();

    final colors = Theme.of(context).colorScheme;
    final isOverlay = widget.isOverlay;
    final textColor = isOverlay ? Colors.white : colors.onSurface;
    final subColor = isOverlay
        ? Colors.white.withValues(alpha: 0.6)
        : colors.onSurface.withValues(alpha: 0.6);
    final faintColor = isOverlay
        ? Colors.white.withValues(alpha: 0.4)
        : colors.onSurface.withValues(alpha: 0.4);
    final cardColor = isOverlay
        ? Colors.white.withValues(alpha: 0.08)
        : colors.surfaceContainerHighest;
    final prefs = UserPrefs();
    final configuredCount = widget.previewCount;
    final showPreview = configuredCount != null ||
        prefs.detailReviewShowPreview(widget.workType);
    final legacyCount = prefs.detailReviewPreviewCount(widget.workType);
    final allowedReviews = configuredCount == 0
        ? _reviews
        : _reviews.take(configuredCount ?? legacyCount).toList();
    final canExpand = configuredCount == 0 && allowedReviews.length > 4;
    final visibleReviews = canExpand && !_expanded
        ? allowedReviews.take(4).toList()
        : allowedReviews;

    return Padding(
      padding: widget.showTitle
          ? widget.padding
          : widget.padding.add(const EdgeInsets.only(top: 12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: _openAll,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                if (widget.showTitle) ...[
                  Container(
                    width: 4,
                    height: 16,
                    decoration: BoxDecoration(
                      color: textColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _title.tr,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                ],
                if (_total > 0) ...[
                  if (widget.showTitle) const SizedBox(width: 8),
                  Text(
                    '共 {n} 条'.trf({'n': _total}),
                    style: TextStyle(fontSize: 12, color: faintColor),
                  ),
                ],
                const Spacer(),
                if (!widget.showTitle)
                  Text('查看全部'.tr,
                      style: TextStyle(fontSize: 12, color: subColor)),
                Icon(Icons.chevron_right, size: 20, color: faintColor),
              ]),
            ),
          ),
          if (_total == 0)
            InkWell(
              onTap: _openAll,
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    _emptyText.tr,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: subColor),
                  ),
                ),
              ),
            )
          else if (showPreview) ...[
            const SizedBox(height: 12),
            if (widget.style == DetailPageModuleStyle.card)
              SizedBox(
                height: 132,
                child: ListView.separated(
                  key: const ValueKey('movie-reviews-horizontal-scroll'),
                  scrollDirection: Axis.horizontal,
                  itemCount: visibleReviews.length + (canExpand ? 1 : 0),
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    if (index == visibleReviews.length) {
                      return Center(
                        child: _buildExpandTextButton(
                          allowedReviews.length - 4,
                          vertical: true,
                        ),
                      );
                    }
                    return SizedBox(
                      width: 260,
                      child: _buildReviewItem(
                        visibleReviews[index],
                        colors,
                        textColor,
                        subColor,
                        faintColor,
                        cardColor,
                      ),
                    );
                  },
                ),
              )
            else ...[
              for (final review in visibleReviews) ...[
                _buildReviewItem(
                  review,
                  colors,
                  textColor,
                  subColor,
                  faintColor,
                  cardColor,
                ),
                const SizedBox(height: 10),
              ],
              if (canExpand)
                Align(
                  alignment: Alignment.centerRight,
                  child: _buildExpandTextButton(allowedReviews.length - 4),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildReviewItem(
    dynamic review,
    ColorScheme colors,
    Color textColor,
    Color subColor,
    Color faintColor,
    Color cardColor,
  ) {
    if (widget.style == DetailPageModuleStyle.minimal) {
      return _buildCompactReviewItem(
        review,
        colors,
        textColor,
        subColor,
        faintColor,
      );
    }
    if (widget.style == DetailPageModuleStyle.douban) {
      return _buildQuoteReviewItem(
        review,
        colors,
        textColor,
        subColor,
        faintColor,
      );
    }
    return _buildStandardReviewItem(
      review,
      colors,
      textColor,
      subColor,
      faintColor,
      cardColor,
    );
  }

  Widget _buildExpandTextButton(
    int remainingCount, {
    bool vertical = false,
  }) {
    final label = _expanded ? '收起'.tr : '展开剩余 {n} 个'.trf({'n': remainingCount});
    return TextButton(
      key: const ValueKey('movie-reviews-expand'),
      onPressed: () => setState(() => _expanded = !_expanded),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        minimumSize: const Size(32, 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: vertical
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final character in label.replaceAll(' ', '').characters)
                  Text(
                    character,
                    style: const TextStyle(fontSize: 11, height: 1.15),
                  ),
              ],
            )
          : Text(label, style: const TextStyle(fontSize: 12)),
    );
  }

  Widget _buildCompactReviewItem(
    dynamic review,
    ColorScheme colors,
    Color textColor,
    Color subColor,
    Color faintColor,
  ) {
    final data = _reviewData(review);
    return InkWell(
      onTap: () => _openReviewDetail(review),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: colors.outlineVariant.withValues(alpha: 0.45),
              width: 0.6,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildReviewTypeTag(data.type, colors, subColor),
            const SizedBox(height: 8),
            _buildReviewContent(
              data,
              textColor,
              maxLines: 3,
              fontSize: 13,
            ),
            const SizedBox(height: 8),
            _buildReviewFooter(data, subColor, faintColor),
          ],
        ),
      ),
    );
  }

  Widget _buildQuoteReviewItem(
    dynamic review,
    ColorScheme colors,
    Color textColor,
    Color subColor,
    Color faintColor,
  ) {
    final data = _reviewData(review);
    return InkWell(
      onTap: () => _openReviewDetail(review),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.format_quote_rounded,
              size: 24,
              color: faintColor,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildReviewTypeTag(data.type, colors, subColor),
                  const SizedBox(height: 8),
                  _buildReviewContent(
                    data,
                    textColor,
                    maxLines: 4,
                    fontSize: 15,
                    height: 1.75,
                  ),
                  const SizedBox(height: 10),
                  _buildReviewFooter(data, subColor, faintColor),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  ({
    int type,
    String reviewer,
    List<String> images,
    DateTime date,
    String content,
  }) _reviewData(dynamic review) {
    return (
      type: review.reviewType as int,
      reviewer: review.reviewer as String,
      images: review.images as List<String>,
      date: (review.reviewDate as DateTime?) ?? review.createdAt as DateTime,
      content: markdownToPlainText(review.content as String),
    );
  }

  Widget _buildReviewTypeTag(
    int reviewType,
    ColorScheme colors,
    Color subColor,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: reviewType == 1
            ? (widget.isOverlay
                ? Colors.white.withValues(alpha: 0.15)
                : colors.surface)
            : colors.primary,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        (reviewType == 1 ? '短评' : '长评').tr,
        style: TextStyle(
          fontSize: 10,
          color: reviewType == 1 ? subColor : colors.onPrimary,
        ),
      ),
    );
  }

  Widget _buildReviewContent(
    ({
      int type,
      String reviewer,
      List<String> images,
      DateTime date,
      String content,
    }) data,
    Color textColor, {
    required int maxLines,
    required double fontSize,
    double height = 1.5,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            data.content,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: fontSize,
              color: textColor,
              height: height,
            ),
          ),
        ),
        if (data.images.isNotEmpty) ...[
          const SizedBox(width: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: 48,
              height: 48,
              child: FadeInLocalImage(
                path: data.images.first,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildReviewFooter(
    ({
      int type,
      String reviewer,
      List<String> images,
      DateTime date,
      String content,
    }) data,
    Color subColor,
    Color faintColor,
  ) {
    return Row(
      children: [
        if (data.reviewer.isNotEmpty)
          Expanded(
            child: Text(
              data.reviewer,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: subColor),
            ),
          )
        else
          const Spacer(),
        Text(
          _formatDate(data.date),
          style: TextStyle(fontSize: 11, color: faintColor),
        ),
      ],
    );
  }

  Widget _buildStandardReviewItem(
    dynamic review,
    ColorScheme colors,
    Color textColor,
    Color subColor,
    Color faintColor,
    Color cardColor,
  ) {
    final int reviewType = review.reviewType as int;
    final String reviewer = review.reviewer as String;
    final List<String> images = review.images as List<String>;
    final DateTime date =
        (review.reviewDate as DateTime?) ?? review.createdAt as DateTime;
    return InkWell(
      onTap: () => _openReviewDetail(review),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: widget.style == DetailPageModuleStyle.outline
              ? Colors.transparent
              : cardColor,
          borderRadius: BorderRadius.circular(8),
          border: widget.style == DetailPageModuleStyle.outline
              ? Border.all(
                  color: colors.outlineVariant.withValues(alpha: 0.8),
                  width: 0.7,
                )
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 类型标签
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: reviewType == 1
                    ? (widget.isOverlay
                        ? Colors.white.withValues(alpha: 0.15)
                        : colors.surface)
                    : colors.primary,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                (review.typeText as String).tr,
                style: TextStyle(
                  fontSize: 10,
                  color: reviewType == 1 ? subColor : colors.onPrimary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            // 评论内容（有图时右侧小缩略图）
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    markdownToPlainText(review.content as String),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style:
                        TextStyle(fontSize: 13, color: textColor, height: 1.5),
                  ),
                ),
                if (images.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: FadeInLocalImage(
                          path: images.first, fit: BoxFit.cover),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            // 评论人 + 日期（优先评价日期，无则创建时间）
            Row(children: [
              if (reviewer.isNotEmpty)
                Expanded(
                  child: Text(
                    reviewer,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: subColor),
                  ),
                )
              else
                const Spacer(),
              Text(
                _formatDate(date),
                style: TextStyle(fontSize: 11, color: faintColor),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
