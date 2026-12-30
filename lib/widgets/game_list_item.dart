import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/data_models.dart';
import '../models/progress_summary.dart';
import '../providers/app_provider.dart';
import 'media_poster_grid_layout.dart';
import '../widgets/fade_in_local_image.dart';
import 'title_cover_placeholder.dart';
import '../widgets/animated_star_rating.dart';
import 'media_poster_cover.dart';
import '../widgets/pressable_scale.dart';
import '../utils/toast_util.dart';
import '../widgets/app_overlay.dart';
import '../l10n/app_strings.dart';

/// 游戏列表项组件 - 网格布局设计
class GameListItem extends StatelessWidget {
  final Game game;
  final MediaPosterGridLayout gridLayout;
  final bool selected;
  final VoidCallback? onTap;

  const GameListItem({
    super.key,
    required this.game,
    required this.gridLayout,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final showCardDate =
        context.select<AppProvider, bool>((p) => p.showGameCardDate);
    final cardDateType =
        context.select<AppProvider, int>((p) => p.gameCardDateType);
    final titleAlign =
        context.select<AppProvider, int>((p) => p.gameCardTitleAlign);
    final ratingAlign =
        context.select<AppProvider, int>((p) => p.gameCardRatingAlign);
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
        context.select<AppProvider, bool>((p) => p.showGameProgress);
    final progress = context.select<AppProvider, ProgressSummary?>(
        (p) => p.gameProgressSummary(game.id));
    return PressableScale(
      onTap: onTap ??
          () => Navigator.pushNamed(context, '/game-detail', arguments: game),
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
            _buildCoverWithOverlays(colors, showCardDate, cardDateType,
                showProgress ? progress : null),
            if (gridLayout.showTitle) ...[
              const SizedBox(height: 6),
              SizedBox(
                height: gridLayout.titleHeight,
                child: Align(
                  alignment: titleAlignment,
                  child: Text(
                    game.title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
            if (gridLayout.showRating) ...[
              const SizedBox(height: 3),
              SizedBox(
                height: gridLayout.ratingHeight,
                child: game.rating != null
                    ? Align(
                        alignment: ratingAlignment,
                        child: AnimatedStarRating(
                          rating: game.rating!,
                          starSize: 12,
                          showNumber: true,
                          alignment: ratingAlignment,
                        ),
                      )
                    : null,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCoverWithOverlays(ColorScheme colors, bool showCardDate,
      int cardDateType, ProgressSummary? progress) {
    final d = cardDateType == 1 ? game.purchaseDate : game.releaseDate;
    return MediaPosterCover(
      date: showCardDate ? d : null,
      progress: progress,
      showProgress: gridLayout.showProgress,
      borderRadius: 8,
      child: _buildCover(colors),
    );
  }

  Widget _buildCover(ColorScheme colors) {
    return FadeInLocalImage(
      path: game.coverPath,
      fit: BoxFit.cover,
      placeholder: TitleCoverPlaceholder(
        title: game.title,
        backgroundColor: colors.surfaceContainerHighest,
        textColor: colors.onSurface.withValues(alpha: 0.55),
      ),
      errorWidget: TitleCoverPlaceholder(
        title: game.title,
        backgroundColor: colors.surfaceContainerHighest,
        textColor: colors.onSurface.withValues(alpha: 0.55),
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
          '确定要删除《{title}》吗？删除后可在回收站恢复。'.trf({'title': game.title}),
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
              await context.read<AppProvider>().removeGame(game.id);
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
