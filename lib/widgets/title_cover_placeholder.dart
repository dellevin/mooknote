import 'package:flutter/material.dart';

/// 无图片时，以条目名称生成文字封面。
class TitleCoverPlaceholder extends StatelessWidget {
  final String title;
  final Color backgroundColor;
  final Color textColor;
  final double fontSize;
  final int maxLines;

  const TitleCoverPlaceholder({
    super.key,
    required this.title,
    required this.backgroundColor,
    required this.textColor,
    this.fontSize = 14,
    this.maxLines = 4,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: backgroundColor,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      child: Text(
        title,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: textColor,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
      ),
    );
  }
}
