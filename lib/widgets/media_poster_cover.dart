import 'package:flutter/material.dart';
import '../models/progress_summary.dart';

/// 封面右下角的日期和进度优先同行，进度线显示在封面下方。
class MediaPosterCover extends StatelessWidget {
  final Widget child;
  final DateTime? date;
  final ProgressSummary? progress;
  final double borderRadius;
  final bool showProgress;

  const MediaPosterCover({
    super.key,
    required this.child,
    this.date,
    this.progress,
    this.borderRadius = 8,
    this.showProgress = true,
  });

  @override
  Widget build(BuildContext context) {
    final summary = progress;
    final hasProgress = showProgress && summary != null && summary.total > 0;
    final d = date;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 2 / 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(borderRadius),
            child: Stack(
              fit: StackFit.expand,
              children: [
                child,
                if (d != null || hasProgress)
                  Positioned(
                    bottom: 6,
                    left: 6,
                    right: 6,
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        if (d != null)
                          _badge('${d.year}.${d.month.toString().padLeft(2, '0')}'),
                        if (hasProgress) _badge('${summary.done}/${summary.total}'),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (showProgress) ...[
          const SizedBox(height: 3),
          SizedBox(
            height: 3,
            child: hasProgress
                ? ExcludeSemantics(
                    child: LinearProgressIndicator(
                      value: (summary.done / summary.total).clamp(0.0, 1.0),
                      minHeight: 3,
                      borderRadius: BorderRadius.zero,
                      color: Theme.of(context).colorScheme.primary,
                      backgroundColor: Colors.black.withValues(alpha: 0.2),
                    ),
                  )
                : null,
          ),
        ],
      ],
    );
  }

  Widget _badge(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
            fontSize: 10, color: Colors.white, fontWeight: FontWeight.w500),
      ),
    );
  }
}
