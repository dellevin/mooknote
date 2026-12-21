import 'package:flutter/material.dart';
import '../models/progress_summary.dart';

class MediaProgressBar extends StatelessWidget {
  final ProgressSummary? summary;
  final Color? color;

  const MediaProgressBar({
    super.key,
    required this.summary,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final progress = summary;
    if (progress == null || progress.total == 0) {
      return const SizedBox.shrink();
    }

    final colors = Theme.of(context).colorScheme;
    final progressColor = color ?? colors.primary;
    final textColor = color ?? colors.onSurface.withValues(alpha: 0.55);
    return SizedBox(
      width: double.infinity,
      child: Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: (progress.done / progress.total).clamp(0.0, 1.0),
                minHeight: 6,
                color: progressColor,
                backgroundColor: progressColor.withValues(alpha: 0.2),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${progress.done}/${progress.total}',
            maxLines: 1,
            style: TextStyle(fontSize: 11, color: textColor),
          ),
        ],
      ),
    );
  }
}
