import 'package:flutter/material.dart';

/// 首页备份弹窗的独立操作行，与完整备份页的卡片布局分开。
class BackupActionTile extends StatelessWidget {
  const BackupActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = onTap != null;
    return Material(
      color: colors.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.38), width: 0.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color:
                    enabled ? colors.surface : colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon,
                  size: 19,
                  color: enabled
                      ? colors.primary
                      : colors.onSurface.withValues(alpha: 0.3)),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: enabled
                              ? colors.onSurface
                              : colors.onSurface.withValues(alpha: 0.4))),
                  const SizedBox(height: 2),
                  Text(description,
                      style: TextStyle(
                          fontSize: 11,
                          height: 1.35,
                          color: colors.onSurface
                              .withValues(alpha: enabled ? 0.45 : 0.3))),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right_rounded,
                size: 18,
                color:
                    colors.onSurface.withValues(alpha: enabled ? 0.3 : 0.15)),
          ]),
        ),
      ),
    );
  }
}
