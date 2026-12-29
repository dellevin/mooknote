import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';

class LanSyncStatusBadge extends StatelessWidget {
  const LanSyncStatusBadge({
    super.key,
    required this.enabled,
    required this.running,
  });

  final bool enabled;
  final bool running;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = !enabled
        ? colors.onSurfaceVariant
        : running
            ? colors.primary
            : colors.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(enabled && !running ? Icons.error_outline_rounded : Icons.circle,
            size: enabled && !running ? 12 : 5, color: color),
        const SizedBox(width: 5),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: Text(enabled ? '开启'.tr : '关闭'.tr,
              key: ValueKey(enabled),
              style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w500, color: color)),
        ),
      ]),
    );
  }
}
