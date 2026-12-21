import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/data_models.dart';
import '../models/progress_summary.dart';
import '../providers/app_provider.dart';
import '../utils/user_prefs.dart';
import '../widgets/fade_in_local_image.dart';
import 'title_cover_placeholder.dart';
import '../widgets/animated_star_rating.dart';
import '../widgets/media_progress_bar.dart';
import '../widgets/pressable_scale.dart';
import '../utils/toast_util.dart';
import '../widgets/app_overlay.dart';
import '../l10n/app_strings.dart';

/// 书籍列表项组件 - 网格布局设计
class BookListItem extends StatelessWidget {
  final Book book;
  final bool selected;
  final VoidCallback? onTap;

  const BookListItem(
      {super.key, required this.book, this.selected = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final showCardDate =
        context.select<AppProvider, bool>((p) => p.showBookCardDate);
    final cardDateType =
        context.select<AppProvider, int>((p) => p.bookCardDateType);
    final titleAlign =
        context.select<AppProvider, int>((p) => p.bookCardTitleAlign);
    final ratingAlign =
        context.select<AppProvider, int>((p) => p.bookCardRatingAlign);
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
    final showProgress =
        context.select<AppProvider, bool>((p) => p.showBookProgress);
    final progress = context.select<AppProvider, ProgressSummary?>(
        (p) => p.bookProgressSummary(book.id));
    return PressableScale(
      onTap: onTap ??
          () => Navigator.pushNamed(context, '/book-detail', arguments: book),
      onLongPress: () => _showDeleteDialog(context),
      child: Container(
        decoration: selected
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.primary, width: 2),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _buildCoverWithDate(colors, showCardDate, cardDateType),
            ),
            if (UserPrefs().showBookTitle) ...[
              const SizedBox(height: 8),
              Align(
                alignment: titleAlignment,
                child: Text(
                  book.title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: colors.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            if (showProgress && progress != null && progress.total > 0) ...[
              const SizedBox(height: 4),
              MediaProgressBar(
                summary: progress,
              ),
            ],
            if (UserPrefs().showBookRating) ...[
              const SizedBox(height: 4),
              if (book.rating != null)
                Align(
                  alignment: ratingAlignment,
                  child: AnimatedStarRating(
                    rating: book.rating!,
                    starSize: 12,
                    showNumber: true,
                    alignment: ratingAlignment,
                  ),
                )
              else
                const SizedBox(height: 16),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCoverWithDate(
      ColorScheme colors, bool showCardDate, int cardDateType) {
    final cover = _buildCover(colors);
    if (!showCardDate) return cover;
    final d = switch (cardDateType) {
      1 => book.startDate,
      2 => book.finishDate,
      _ => book.publishDate,
    };
    if (d == null) return cover;
    final label = '${d.year}.${d.month.toString().padLeft(2, '0')}';
    return Stack(children: [
      Positioned.fill(child: cover),
      Positioned(right: 4, bottom: 4, child: _dateBadge(label)),
    ]);
  }

  Widget _dateBadge(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label,
          style: const TextStyle(
              fontSize: 10, color: Colors.white, fontWeight: FontWeight.w500)),
    );
  }

  Widget _buildCover(ColorScheme colors) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
      ),
      clipBehavior: Clip.antiAlias,
      child: FadeInLocalImage(
        path: book.coverPath,
        fit: BoxFit.cover,
        placeholder: TitleCoverPlaceholder(
          title: book.title,
          backgroundColor: colors.surfaceContainerHighest,
          textColor: colors.onSurface.withValues(alpha: 0.55),
        ),
        errorWidget: TitleCoverPlaceholder(
          title: book.title,
          backgroundColor: colors.surfaceContainerHighest,
          textColor: colors.onSurface.withValues(alpha: 0.55),
        ),
      ),
    );
  }

  void _showDeleteDialog(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    appDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: colors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          '确认删除'.tr,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: colors.onSurface,
          ),
        ),
        content: Text(
          '确定要删除《{title}》吗？删除后可在回收站恢复。'.trf({'title': book.title}),
          style: TextStyle(
            fontSize: 14,
            color: colors.onSurface.withValues(alpha: 0.6),
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
              foregroundColor: colors.onSurface.withValues(alpha: 0.6),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            child: Text('取消'.tr),
          ),
          ElevatedButton(
            onPressed: () async {
              await context.read<AppProvider>().removeBook(book.id);
              if (!context.mounted) return;
              Navigator.pop(context);
              ToastUtil.show(context, '已删除'.tr);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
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
