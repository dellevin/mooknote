import 'package:flutter/material.dart';

/// 弹窗内返回上一级；独立页面继续使用全局 AppBackButton。
class BackupSheetBackButton extends StatelessWidget {
  const BackupSheetBackButton({super.key, this.enabled = true});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: IconButton(
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        onPressed: enabled ? () => Navigator.maybePop(context) : null,
        icon: const Icon(Icons.chevron_left_rounded, size: 22),
        style: IconButton.styleFrom(
          foregroundColor: colors.onSurfaceVariant,
          backgroundColor: colors.surfaceContainerHigh,
          disabledForegroundColor: colors.onSurface.withValues(alpha: 0.25),
          disabledBackgroundColor:
              colors.surfaceContainerHigh.withValues(alpha: 0.5),
          minimumSize: const Size.square(36),
          fixedSize: const Size.square(36),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.padded,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    );
  }
}
