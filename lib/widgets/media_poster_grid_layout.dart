import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 三类媒体网格共用的尺寸：封面固定 2:3，下方显示进度线、标题和评分。
class MediaPosterGridLayout {
  final bool showTitle;
  final bool showRating;
  final bool showProgress;
  final double titleHeight;
  final double ratingHeight;

  MediaPosterGridLayout.of(
    BuildContext context, {
    required this.showTitle,
    required this.showRating,
    required this.showProgress,
  })  : titleHeight = _lineHeight(context, 13, FontWeight.w500),
        ratingHeight = math.max(16, _lineHeight(context, 12, FontWeight.w600));

  static double _lineHeight(
      BuildContext context, double fontSize, FontWeight weight) {
    final painter = TextPainter(
      text: TextSpan(
        text: '国Ag0',
        style: DefaultTextStyle.of(context).style.merge(
              TextStyle(fontSize: fontSize, fontWeight: weight),
            ),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    )..layout();
    final height = painter.height.ceilToDouble();
    painter.dispose();
    return height;
  }

  double itemExtent(double itemWidth) =>
      itemWidth * 1.5 +
      (showProgress ? 6 : 0) +
      (showTitle ? 6 + titleHeight : 0) +
      (showRating ? 3 + ratingHeight : 0);
}
