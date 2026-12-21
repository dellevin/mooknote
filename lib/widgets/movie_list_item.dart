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

/// 观影列表项组件 - 网格布局设计
class MovieListItem extends StatelessWidget {
  final Movie movie;
  final bool selected;
  final VoidCallback? onTap;

  const MovieListItem(
      {super.key, required this.movie, this.selected = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final showCardDate =
        context.select<AppProvider, bool>((p) => p.showMovieCardDate);
    final cardDateType =
        context.select<AppProvider, int>((p) => p.movieCardDateType);
    final titleAlign =
        context.select<AppProvider, int>((p) => p.movieCardTitleAlign);
    final ratingAlign =
        context.select<AppProvider, int>((p) => p.movieCardRatingAlign);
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
        context.select<AppProvider, bool>((p) => p.showMovieProgress);
    final progress = context.select<AppProvider, ProgressSummary?>(
        (p) => p.movieProgressSummary(movie.id));
    return PressableScale(
      onTap: onTap ??
          () => Navigator.pushNamed(context, '/movie-detail', arguments: movie),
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
              child: _buildPosterWithDate(colors, showCardDate, cardDateType),
            ),
            if (UserPrefs().showMovieTitle) ...[
              const SizedBox(height: 8),
              Align(
                alignment: titleAlignment,
                child: Text(
                  movie.title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Theme.of(context).colorScheme.onSurface,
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
            if (UserPrefs().showMovieRating) ...[
              const SizedBox(height: 4),
              if (movie.rating != null)
                Align(
                  alignment: ratingAlignment,
                  child: AnimatedStarRating(
                    rating: movie.rating!,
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

  Widget _buildPosterWithDate(
      ColorScheme colors, bool showCardDate, int cardDateType) {
    final poster = _buildPoster(colors);
    if (!showCardDate) return poster;
    final d = cardDateType == 1 ? movie.watchDate : movie.releaseDate;
    if (d == null) return poster;
    final label = '${d.year}.${d.month.toString().padLeft(2, '0')}';
    return Stack(children: [
      Positioned.fill(child: poster),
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

  Widget _buildPoster(ColorScheme colors) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: FadeInLocalImage(
        path: movie.posterPath,
        fit: BoxFit.cover,
        placeholder: TitleCoverPlaceholder(
          title: movie.title,
          backgroundColor: colors.surfaceContainerHighest,
          textColor: colors.onSurface.withValues(alpha: 0.55),
        ),
        errorWidget: TitleCoverPlaceholder(
          title: movie.title,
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
          '确定要删除《{title}》吗？删除后可在回收站恢复。'.trf({'title': movie.title}),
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
              await context.read<AppProvider>().removeMovie(movie.id);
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
