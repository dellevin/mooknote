import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import 'app_overlay.dart';

/// 四类内容共用的分享方式弹层，只在用户选择后执行对应分享动作。
Future<void> showShareOptionsSheet({
  required BuildContext context,
  required VoidCallback onShareImage,
  required VoidCallback onShareLink,
  required VoidCallback onCopyLink,
}) async {
  final colors = Theme.of(context).colorScheme;
  await appModalBottomSheet<void>(
    context: context,
    backgroundColor: colors.surface,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) {
      final options = [
        (Icons.image_outlined, '图片分享', '生成并发送当前海报图片', onShareImage),
        (Icons.link_rounded, '链接分享', '只发送公开网页，不发送海报图片', onShareLink),
        (Icons.copy_outlined, '复制链接', '复制分享文案与链接', onCopyLink),
      ];
      return SingleChildScrollView(
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 32,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.onSurface.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 0, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('选择分享方式'.tr,
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface)),
                      ),
                      IconButton(
                        tooltip: '关闭'.tr,
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: Icon(Icons.close_rounded,
                            size: 20, color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Material(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < options.length; i++) ...[
                        if (i > 0)
                          Divider(
                              height: 1,
                              thickness: 0.5,
                              indent: 68,
                              color:
                                  colors.outlineVariant.withValues(alpha: 0.5)),
                        InkWell(
                          onTap: () {
                            Navigator.pop(sheetContext);
                            options[i].$4();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 16),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: colors.onSurface
                                        .withValues(alpha: 0.06),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(options[i].$1,
                                      size: 20, color: colors.onSurface),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(options[i].$2.tr,
                                          style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              color: colors.onSurface)),
                                      const SizedBox(height: 4),
                                      Text(options[i].$3.tr,
                                          style: TextStyle(
                                              fontSize: 12,
                                              height: 1.5,
                                              color: colors.onSurfaceVariant)),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(Icons.chevron_right_rounded,
                                    size: 18, color: colors.onSurfaceVariant),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
