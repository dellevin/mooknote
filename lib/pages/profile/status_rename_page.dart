import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../l10n/app_strings.dart';
import '../../providers/app_provider.dart';
import '../../utils/status_labels.dart';
import '../../utils/user_prefs.dart';
import '../../utils/toast_util.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/edit_sheets.dart';

/// 主页模块状态自定义：影视 / 阅读 / 游戏各 4 个状态。
/// 支持自定义显示文案、主页显隐与拖拽排序；底层状态 key 不变。
class StatusRenamePage extends StatefulWidget {
  const StatusRenamePage({super.key});

  @override
  State<StatusRenamePage> createState() => _StatusRenamePageState();
}

class _StatusRenamePageState extends State<StatusRenamePage> {
  static const _modules = [
    ('movie', '影视'),
    ('book', '阅读'),
    ('game', '游戏'),
  ];

  final UserPrefs _prefs = UserPrefs();
  final Map<String, Map<String, TextEditingController>> _controllers = {};
  final Map<String, List<String>> _order = {};
  final Map<String, Map<String, bool>> _visibility = {};
  String _selectedType = 'movie';

  @override
  void initState() {
    super.initState();
    for (final (type, _) in _modules) {
      final saved = _prefs.customStatusLabels(type);
      final keys = StatusLabels.orderedKeys(type);
      _controllers[type] = {
        for (final key in keys)
          key: TextEditingController(text: saved[key] ?? ''),
      };
      _order[type] = List<String>.from(keys);
      final savedVisibility = _prefs.customStatusVisibility(type);
      _visibility[type] = {
        for (final key in keys) key: savedVisibility[key] != false,
      };
    }
  }

  @override
  void dispose() {
    for (final module in _controllers.values) {
      for (final controller in module.values) {
        controller.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _save() async {
    for (final (type, _) in _modules) {
      final map = <String, String>{};
      _controllers[type]!.forEach((key, controller) {
        final value = controller.text.trim();
        if (value.isNotEmpty) map[key] = value;
      });
      await _prefs.setCustomStatusLabels(type, map);
      await _prefs.setCustomStatusOrder(type, _order[type]!);
      await _prefs.setCustomStatusVisibility(type, _visibility[type]!);
    }
    if (!mounted) return;
    context.read<AppProvider>().notifyStatusLabelsChanged();
    ToastUtil.show(context, '已保存'.tr);
    Navigator.pop(context);
  }

  void _resetAll() {
    setState(() {
      for (final (type, _) in _modules) {
        for (final controller in _controllers[type]!.values) {
          controller.clear();
        }
        _order[type] = List<String>.from(StatusLabels.defaults[type]!.keys);
        _visibility[type] = {
          for (final key in StatusLabels.defaults[type]!.keys) key: true,
        };
      }
    });
  }

  Future<void> _editLabel(String type, String key) async {
    final controller = _controllers[type]![key]!;
    final result = await TextEditSheet.show(
      context: context,
      title: StatusLabels.defaults[type]![key]!.tr,
      initialText: controller.text,
      hintText: '自定义名称（可选）'.tr,
      compact: true,
    );
    if (!mounted || result == null) return;
    setState(
        () => controller.text = result.trim().characters.take(8).toString());
  }

  void _setVisibility(String type, String key, bool visible) {
    final values = _visibility[type]!;
    if (!visible && values.values.where((value) => value).length <= 1) {
      ToastUtil.show(context, '至少保留一个显示状态'.tr);
      return;
    }
    setState(() => values[key] = visible);
  }

  void _onReorder(String type, int oldIndex, int newIndex) {
    setState(() {
      final list = _order[type]!;
      if (newIndex > oldIndex) newIndex -= 1;
      final item = list.removeAt(oldIndex);
      list.insert(newIndex, item);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final selectedTitle =
        _modules.firstWhere((module) => module.$1 == _selectedType).$2.tr;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('主页模块状态自定义'.tr),
        actions: [
          TextButton(
            onPressed: _resetAll,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor: colors.onSurface.withValues(alpha: 0.62),
            ),
            child: Text('恢复默认'.tr),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          _buildGuideCard(colors),
          const SizedBox(height: 18),
          _buildModuleSwitcher(colors),
          const SizedBox(height: 22),
          Row(
            children: [
              Text(
                selectedTitle,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '{n} 个状态'.trf({'n': _order[_selectedType]!.length}),
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0.03, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: ReorderableListView.builder(
              key: ValueKey(_selectedType),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: _order[_selectedType]!.length,
              itemBuilder: (context, index) => _buildField(
                colors,
                _selectedType,
                _order[_selectedType]![index],
                index,
              ),
              onReorder: (oldIndex, newIndex) =>
                  _onReorder(_selectedType, oldIndex, newIndex),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
          child: FilledButton.icon(
            key: const ValueKey('status-rename-save'),
            onPressed: _save,
            icon: const Icon(Icons.check_rounded, size: 19),
            label: Text('保存'.tr),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              backgroundColor: colors.onSurface,
              foregroundColor: colors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGuideCard(ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colors.onSurface,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              Icons.tune_rounded,
              size: 20,
              color: colors.surface,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '影视、阅读、游戏状态命名与排序'.tr,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${'点击状态名称进行修改，最多 8 个字'.tr}\n'
                  '${'开关控制主页显示，拖动手柄调整顺序'.tr}',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.55,
                    color: colors.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),

        ],
      ),
    );
  }

  Widget _buildModuleSwitcher(ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          for (final (type, title) in _modules)
            Expanded(
              child: _buildModuleOption(colors, type, title.tr),
            ),
        ],
      ),
    );
  }

  Widget _buildModuleOption(
    ColorScheme colors,
    String type,
    String title,
  ) {
    final selected = type == _selectedType;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: () {
          FocusScope.of(context).unfocus();
          setState(() => _selectedType = type);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? colors.onSurface : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _moduleIcon(type),
                size: 17,
                color: selected
                    ? colors.surface
                    : colors.onSurface.withValues(alpha: 0.48),
              ),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? colors.surface
                      : colors.onSurface.withValues(alpha: 0.62),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _moduleIcon(String type) => switch (type) {
        'book' => Icons.menu_book_outlined,
        'game' => Icons.sports_esports_outlined,
        _ => Icons.movie_outlined,
      };

  Widget _buildField(ColorScheme colors, String type, String key, int index) {
    final defaultLabel = StatusLabels.defaults[type]![key]!.tr;
    final customLabel = _controllers[type]![key]!.text.trim();
    final visible = _visibility[type]![key] != false;
    return AnimatedOpacity(
      key: ValueKey('$type-$key'),
      duration: const Duration(milliseconds: 180),
      opacity: visible ? 1 : 0.58,
      child: Container(
        margin: const EdgeInsets.only(bottom: 7),
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.42),
            width: 0.6,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                '${index + 1}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: colors.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: InkWell(
                key: ValueKey('$type-$key-edit'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => _editLabel(type, key),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              customLabel.isEmpty ? defaultLabel : customLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              customLabel.isEmpty
                                  ? '点击修改名称'.tr
                                  : '默认名称：{name}'.trf({'name': defaultLabel}),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: colors.onSurface.withValues(alpha: 0.4),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.edit_outlined,
                        size: 16,
                        color: colors.onSurface.withValues(alpha: 0.34),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Switch.adaptive(
              key: ValueKey('$type-$key-visible'),
              value: visible,
              onChanged: (value) => _setVisibility(type, key, value),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            ReorderableDragStartListener(
              index: index,
              child: Tooltip(
                message: '拖动排序'.tr,
                child: SizedBox(
                  width: 34,
                  height: 42,
                  child: Icon(
                    Icons.drag_indicator_rounded,
                    size: 20,
                    color: colors.onSurface.withValues(alpha: 0.3),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
