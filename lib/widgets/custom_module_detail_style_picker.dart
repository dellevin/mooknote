import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../utils/user_prefs.dart';
import 'app_overlay.dart';

const _styles = [
  (0, Icons.article_outlined, '默认样式', '标准封面顶部布局'),
  (2, Icons.layers_outlined, '浅色极简', '海报卡片 + 浅色信息卡片层叠'),
  (3, Icons.art_track_outlined, '豆瓣风格', '海报左置 + 模糊背景信息头'),
];

/// 两个入口共用同一份偏好与选择弹窗，不影响影视等内置模块的样式。
Future<void> showCustomModuleDetailStylePicker(BuildContext context) async {
  final colors = Theme.of(context).colorScheme;
  final selected = UserPrefs().customModuleDetailPageStyle;
  await appModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colors.onSurface.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerLeft,
              child: Text('详情页样式'.tr,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < _styles.length; i++) ...[
              if (i > 0) Divider(height: 1, color: colors.outlineVariant),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(_styles[i].$2,
                      color: selected == _styles[i].$1
                          ? colors.primary
                          : colors.onSurfaceVariant),
                ),
                title: Text(_styles[i].$3.tr,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: selected == _styles[i].$1
                            ? FontWeight.w600
                            : FontWeight.w400)),
                subtitle: Text(_styles[i].$4.tr,
                    style: TextStyle(
                        fontSize: 12, color: colors.onSurfaceVariant)),
                trailing: selected == _styles[i].$1
                    ? Icon(Icons.check_circle, size: 20, color: colors.primary)
                    : const Icon(Icons.chevron_right, size: 18),
                onTap: () async {
                  await UserPrefs()
                      .setCustomModuleDetailPageStyle(_styles[i].$1);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class CustomModuleDetailStyleTile extends StatelessWidget {
  const CustomModuleDetailStyleTile({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: UserPrefs(),
      builder: (context, _) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => showCustomModuleDetailStylePicker(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
          child: Row(children: [
            Expanded(
                child: Text('详情页样式'.tr,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600))),
            Text(
                _styles
                    .firstWhere((style) =>
                        style.$1 == UserPrefs().customModuleDetailPageStyle)
                    .$3
                    .tr,
                style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurface.withValues(alpha: 0.45))),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right,
                size: 18, color: colors.onSurface.withValues(alpha: 0.25)),
          ]),
        ),
      ),
    );
  }
}
