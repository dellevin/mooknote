import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../l10n/app_strings.dart';
import '../../providers/app_provider.dart';
import '../../utils/status_labels.dart';
import '../../utils/user_prefs.dart';
import '../../utils/toast_util.dart';
import '../../widgets/app_back_button.dart';

/// 主页模块状态自定义：影视 / 阅读 / 游戏各 4 个状态。
/// 支持自定义显示文案（留空用默认名）与拖拽调整显示顺序；底层状态 key 不变。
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
      }
    });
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
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('主页模块状态自定义'.tr),
        actions: [
          TextButton(onPressed: _save, child: Text('保存'.tr)),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 0, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    '${'留空则使用默认名称，自定义名称最多 8 个字'.tr}\n${'拖动右侧手柄可调整状态显示顺序'.tr}',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.6,
                      color: colors.onSurface.withValues(alpha: 0.45),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _resetAll,
                  child: Text('恢复默认'.tr),
                ),
              ],
            ),
          ),
          for (final (type, title) in _modules) ...[
            _buildSectionHeader(colors, title.tr),
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: _order[type]!.length,
              itemBuilder: (context, index) =>
                  _buildField(colors, type, _order[type]![index], index),
              onReorder: (oldIndex, newIndex) =>
                  _onReorder(type, oldIndex, newIndex),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionHeader(ColorScheme colors, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: colors.onSurface.withValues(alpha: 0.55),
        ),
      ),
    );
  }

  Widget _buildField(ColorScheme colors, String type, String key, int index) {
    final defaultLabel = StatusLabels.defaults[type]![key]!.tr;
    return Container(
      key: ValueKey('$type-$key'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.5),
          width: 0.5,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controllers[type]![key],
              maxLength: 8,
              textInputAction: index == _order[type]!.length - 1
                  ? TextInputAction.done
                  : TextInputAction.next,
              onTapOutside: (_) => FocusScope.of(context).unfocus(),
              style: TextStyle(fontSize: 14, color: colors.onSurface),
              decoration: InputDecoration(
                labelText: defaultLabel,
                floatingLabelBehavior: FloatingLabelBehavior.always,
                counterText: '',
                isDense: true,
                filled: true,
                fillColor: colors.surface,
                hintText: '自定义名称（可选）'.tr,
                hintStyle: TextStyle(
                  fontSize: 13,
                  color: colors.onSurface.withValues(alpha: 0.3),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(
                    color: colors.outlineVariant.withValues(alpha: 0.45),
                    width: 0.5,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: colors.primary, width: 1),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          ReorderableDragStartListener(
            index: index,
            child: SizedBox(
              width: 40,
              height: 48,
              child: Icon(
                Icons.drag_indicator,
                size: 20,
                color: colors.onSurface.withValues(alpha: 0.35),
              ),
            ),
          ),
        ],
      ),
    );
  }

}
