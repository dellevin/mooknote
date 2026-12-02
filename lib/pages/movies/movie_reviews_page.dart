import 'package:flutter/material.dart';
import '../../utils/markdown_utils.dart';
import 'package:provider/provider.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import '../../providers/app_provider.dart';
import '../../models/data_models.dart';
import '../../utils/toast_util.dart';
import 'movie_review_form_page.dart';
import 'movie_review_detail_page.dart';
import '../../widgets/review_date_filter_sheet.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_overlay.dart';
import '../../widgets/image_grid_editor.dart';
import '../../l10n/app_strings.dart';

/// 影视影评列表页面
class MovieReviewsPage extends StatefulWidget {
  final Movie movie;

  const MovieReviewsPage({super.key, required this.movie});

  @override
  State<MovieReviewsPage> createState() => _MovieReviewsPageState();
}

class _MovieReviewsPageState extends State<MovieReviewsPage> {
  List<MovieReview> _reviews = [];
  List<MovieReview> _filteredReviews = [];
  bool _isLoading = true;
  bool _isSearching = false;
  DateTimeRange? _dateRange;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadReviews();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadReviews() async {
    setState(() => _isLoading = true);
    final reviews = await context.read<AppProvider>().getMovieReviews(widget.movie.id);
    if (!mounted) return;
    setState(() {
      _reviews = reviews;
      _filteredReviews = _filterReviews(reviews);
      _isLoading = false;
    });
  }

  List<MovieReview> _filterReviews(List<MovieReview> reviews) {
    final query = _searchController.text.toLowerCase();
    return reviews.where((review) {
      final matchesKeyword = query.isEmpty ||
          review.content.toLowerCase().contains(query) ||
          review.reviewer.toLowerCase().contains(query) ||
          review.source.toLowerCase().contains(query);
      if (!matchesKeyword || _dateRange == null) return matchesKeyword;
      final reviewDate = review.reviewDate ?? review.createdAt;
      final date = DateTime(reviewDate.year, reviewDate.month, reviewDate.day);
      return !date.isBefore(_dateRange!.start) && !date.isAfter(_dateRange!.end);
    }).toList();
  }

  void _toggleSearch() {
    if (_isSearching) _searchController.clear();
    setState(() {
      _isSearching = !_isSearching;
      _filteredReviews = _filterReviews(_reviews);
    });
  }

  void _onSearchChanged(String query) {
    setState(() => _filteredReviews = _filterReviews(_reviews));
  }

  Future<void> _pickDateRange() async {
    final result = await showReviewDateFilterSheet(
      context: context,
      initialRange: _dateRange,
    );
    if (!mounted || result == null) return;
    setState(() {
      _dateRange = result.range;
      _filteredReviews = _filterReviews(_reviews);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: '搜索影评内容、评论人、来源...'.tr,
                  hintStyle: TextStyle(color: colors.onSurface.withValues(alpha: 0.4)),
                  border: InputBorder.none,
                ),
                style: TextStyle(color: colors.onSurface),
                onChanged: _onSearchChanged,
              )
            : Text('影评'.tr),
        actions: [
          if (!_isSearching)
            IconButton(
              icon: Icon(_dateRange == null ? Icons.date_range_outlined : Icons.date_range),
              color: _dateRange == null ? null : colors.primary,
              tooltip: '筛选日期'.tr,
              onPressed: _pickDateRange,
            ),
          // 搜索按钮
          IconButton(
            icon: Icon(_isSearching ? Icons.close : Icons.search),
            onPressed: _toggleSearch,
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        onPressed: () => _navigateToAddReview(),
        icon: const Icon(Icons.add, size: 20),
        label: Text('添加影评'.tr),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _filteredReviews.isEmpty
              ? _buildEmptyState()
              : _buildReviewList(),
    );
  }

  Widget _buildEmptyState() {
    final colors = Theme.of(context).colorScheme;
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
            child: Icon(
              Icons.rate_review_outlined,
              size: 40,
              color: colors.onSurface.withValues(alpha: 0.25),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            _searchController.text.isNotEmpty || _dateRange != null
                ? '未找到匹配的内容'.tr
                : '暂无影评'.tr,
            style: TextStyle(
              fontSize: 16,
              color: colors.onSurface.withValues(alpha: 0.4),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildReviewList() {
    return MasonryGridView.count(
      crossAxisCount: 2,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      padding: const EdgeInsets.all(12),
      itemCount: _filteredReviews.length,
      itemBuilder: (context, index) {
        final review = _filteredReviews[index];
        return _buildReviewCard(review);
      },
    );
  }

  Widget _buildReviewCard(MovieReview review) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => _navigateToReviewDetail(review),
      onLongPress: () => _showDeleteDialog(review),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 类型标签
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: review.reviewType == 1
                    ? colors.surface
                    : colors.primary,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                review.typeText.tr,
                style: TextStyle(
                  fontSize: 10,
                  color: review.reviewType == 1
                      ? colors.onSurface.withValues(alpha: 0.6)
                      : colors.onPrimary,
                ),
              ),
            ),

            const SizedBox(height: 8),

            // 评论内容
            Text(
              markdownToPlainText(review.content),
              maxLines: review.reviewType == 1 ? 4 : 8,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: colors.onSurface,
                height: 1.5,
              ),
            ),

            // 图片（有图时显示首图）
            if (review.images.isNotEmpty) ...[
              const SizedBox(height: 10),
              ReviewImageThumb(images: review.images),
            ],

            const SizedBox(height: 12),

            // 底部信息
            Row(
              children: [
                // 评论人
                if (review.reviewer.isNotEmpty)
                  Expanded(
                    child: Text(
                      review.reviewer,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurface.withValues(alpha: 0.6),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 4),

            // 来源和日期一行
            Row(
              children: [
                // 来源
                if (review.source.isNotEmpty)
                  Expanded(
                    child: Text(
                      review.source,
                      style: TextStyle(
                        fontSize: 10,
                        color: colors.onSurface.withValues(alpha: 0.4),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                // 日期（优先影评日期，无则创建时间）
                Text(
                  _formatDate(review.reviewDate ?? review.createdAt),
                  style: TextStyle(
                    fontSize: 10,
                    color: colors.onSurface.withValues(alpha: 0.4),
                  ),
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

  void _navigateToAddReview() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MovieReviewFormPage(movieId: widget.movie.id),
      ),
    ).then((_) => _loadReviews());
  }

  void _navigateToReviewDetail(MovieReview review) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MovieReviewDetailPage(
          review: review,
          movieId: widget.movie.id,
        ),
      ),
    ).then((_) => _loadReviews());
  }

  void _showDeleteDialog(MovieReview review) {
    appDialog(
      context: context,
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return AlertDialog(
          backgroundColor: colors.surface,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: Text('确认删除'.tr, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: colors.onSurface)),
          content: Text('确定要删除这条影评吗？删除后可在回收站恢复。'.tr,
              style: TextStyle(fontSize: 14, color: colors.onSurface.withValues(alpha: 0.6), height: 1.5)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('取消'.tr, style: TextStyle(color: colors.onSurface.withValues(alpha: 0.6))),
            ),
            ElevatedButton(
              onPressed: () async {
                await context.read<AppProvider>().removeMovieReview(review.id);
                if (!context.mounted) return;
                Navigator.pop(context);
                _loadReviews();
                ToastUtil.show(context, '已删除'.tr);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.error, foregroundColor: colors.onError, elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
              child: Text('删除'.tr),
            ),
          ],
          actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        );
      },
    );
  }
}
