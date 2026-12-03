import 'package:flutter/material.dart';
import '../../widgets/app_back_button.dart';
import '../../l10n/app_strings.dart';
import '../../utils/user_prefs.dart';
import '../../utils/toast_util.dart';
import '../../services/app_icon_channel.dart';

/// 应用图标选择页面
class AppIconPickerPage extends StatefulWidget {
  const AppIconPickerPage({super.key});

  @override
  State<AppIconPickerPage> createState() => _AppIconPickerPageState();
}

class _AppIconPickerPageState extends State<AppIconPickerPage> {
  final UserPrefs _userPrefs = UserPrefs();
  String _currentIconName = 'app_icon';

  final List<Map<String, String>> _icons = [
    {'name': 'app_icon', 'label': '默认图标'},
    {'name': 'app_icon2', 'label': '风格二'},
    {'name': 'app_icon_m', 'label': '风格三'},
    {'name': 'app_icon_mm1', 'label': '风格四'},
    {'name': 'app_icon_mm2', 'label': '风格五'},
  ];

  static const _pngIcons = {'app_icon_m', 'app_icon_mm1', 'app_icon_mm2'};

  @override
  void initState() {
    super.initState();
    _loadCurrentIcon();
  }

  Future<void> _loadCurrentIcon() async {
    final nativeIcon = await AppIconChannel.getCurrentIcon();
    if (!mounted) return;
    setState(() => _currentIconName = nativeIcon);
  }

  Future<void> _selectIcon(String iconName) async {
    if (iconName == _currentIconName) return;
    try {
      final success = await AppIconChannel.switchIcon(iconName);
      if (success) {
        await _userPrefs.setAppIconName(iconName);
        if (!mounted) return;
        setState(() => _currentIconName = iconName);
        ToastUtil.show(context, '图标已切换，请返回桌面查看'.tr);
      } else {
        if (mounted) ToastUtil.show(context, '图标切换失败'.tr);
      }
    } catch (e) {
      if (mounted) ToastUtil.show(context, '切换出错: {e}'.trf({'e': e}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surfaceContainerHigh,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('应用图标'.tr),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
            child: Text(
              '选择显示在桌面的应用图标'.tr,
              style: TextStyle(
                fontSize: 12,
                color: colors.onSurface.withValues(alpha: 0.45),
              ),
            ),
          ),
          for (var index = 0; index < _icons.length; index++) ...[
            _buildIconOption(
              colors,
              _icons[index]['name']!,
              _icons[index]['label']!.tr,
              _currentIconName == _icons[index]['name'],
            ),
            if (index != _icons.length - 1) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildIconOption(
    ColorScheme colors,
    String iconName,
    String label,
    bool isSelected,
  ) {
    final extension = _pngIcons.contains(iconName) ? '.png' : '.webp';
    return Semantics(
      selected: isSelected,
      button: true,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _selectIcon(iconName),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? colors.primary.withValues(alpha: 0.65)
                  : colors.outlineVariant.withValues(alpha: 0.4),
              width: isSelected ? 1 : 0.5,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colors.outlineVariant.withValues(alpha: 0.5),
                    width: 0.5,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  'assets/icon/$iconName$extension',
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => ColoredBox(
                    color: colors.surfaceContainerHighest,
                    child: Icon(
                      Icons.image_not_supported_outlined,
                      size: 20,
                      color: colors.onSurface.withValues(alpha: 0.3),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: isSelected ? colors.primary : colors.onSurface,
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                child: Icon(
                  isSelected
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  key: ValueKey(isSelected),
                  size: 21,
                  color: isSelected
                      ? colors.primary
                      : colors.onSurface.withValues(alpha: 0.2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
