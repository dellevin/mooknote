import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../widgets/app_overlay.dart';
import 'edit_sheets.dart';
import '../l10n/app_strings.dart';

/// 时长选择器底部弹窗
/// - 默认「时:分」两列（影视时长）
/// - [showDays] 为 true 时为「天 / 时 / 分」三列（阅读时长）
/// 返回总分钟数，取消返回 null
class DurationPicker {
  /// 显示时长选择器
  /// [initialMinutes] 初始总分钟数
  static Future<int?> show({
    required BuildContext context,
    int initialMinutes = 0,
    String title = '影视总时长',
    bool showDays = false,
  }) {
    return appModalBottomSheet<int>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => _DurationPickerSheet(
        initialMinutes: initialMinutes,
        title: title,
        showDays: showDays,
      ),
    );
  }

  /// 手动填写秒级时长；时/分/秒三格，返回总秒数
  static Future<int?> showManualSeconds({
    required BuildContext context,
    int initialSeconds = 0,
    String title = '时长',
  }) {
    final key = GlobalKey<_ManualSecondsFieldsState>();
    return showEditSheet<int>(
      context: context,
      title: title.tr,
      compact: true,
      actionBuilder: (ctx) => editSheetDoneButton(
        ctx,
        '确定'.tr,
        () => Navigator.pop(ctx, key.currentState?.totalSeconds ?? 0),
      ),
      contentBuilder: (_) => _ManualSecondsFields(
        key: key,
        initialSeconds: initialSeconds,
      ),
    );
  }

  /// 秒级滚轮选择器（时:分:秒），返回总秒数
  static Future<int?> showSeconds({
    required BuildContext context,
    int initialSeconds = 0,
    String title = '时长',
  }) {
    return appModalBottomSheet<int>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => _SecondPickerSheet(
        initialSeconds: initialSeconds,
        title: title,
      ),
    );
  }

  /// 手动填写时长；影视使用时/分，阅读时长可增加天数输入。
  static Future<int?> showManual({
    required BuildContext context,
    int initialMinutes = 0,
    String title = '影视总时长',
    bool showDays = false,
  }) {
    final key = GlobalKey<_ManualDurationFieldsState>();
    return showEditSheet<int>(
      context: context,
      title: title.tr,
      compact: true,
      actionBuilder: (ctx) => editSheetDoneButton(
        ctx,
        '确定'.tr,
        () => Navigator.pop(ctx, key.currentState?.totalMinutes ?? 0),
      ),
      contentBuilder: (_) => _ManualDurationFields(
        key: key,
        initialMinutes: initialMinutes,
        showDays: showDays,
      ),
    );
  }
}

/// 秒级手动填写（时/分/秒）
class _ManualSecondsFields extends StatefulWidget {
  final int initialSeconds;

  const _ManualSecondsFields({super.key, required this.initialSeconds});

  @override
  State<_ManualSecondsFields> createState() => _ManualSecondsFieldsState();
}

class _ManualSecondsFieldsState extends State<_ManualSecondsFields> {
  late final TextEditingController _hoursController;
  late final TextEditingController _minutesController;
  late final TextEditingController _secondsController;

  int get totalSeconds {
    final hours = int.tryParse(_hoursController.text.trim()) ?? 0;
    final minutes = int.tryParse(_minutesController.text.trim()) ?? 0;
    final seconds = int.tryParse(_secondsController.text.trim()) ?? 0;
    return hours * 3600 + minutes * 60 + seconds;
  }

  @override
  void initState() {
    super.initState();
    final hours = widget.initialSeconds ~/ 3600;
    final minutes = (widget.initialSeconds % 3600) ~/ 60;
    final seconds = widget.initialSeconds % 60;
    _hoursController = TextEditingController(text: hours > 0 ? '$hours' : '');
    _minutesController =
        TextEditingController(text: minutes > 0 ? '$minutes' : '');
    _secondsController =
        TextEditingController(text: seconds > 0 ? '$seconds' : '');
  }

  @override
  void dispose() {
    _hoursController.dispose();
    _minutesController.dispose();
    _secondsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    InputDecoration decoration(String label) => InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: colors.onSurface.withValues(alpha: 0.4)),
          filled: true,
          fillColor: colors.surfaceContainerHigh,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: colors.primary, width: 1),
          ),
        );

    Widget field(
      TextEditingController controller,
      String label, {
      bool autofocus = false,
    }) {
      return Expanded(
        child: TextField(
          controller: controller,
          autofocus: autofocus,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: TextStyle(fontSize: 15, color: colors.onSurface),
          decoration: decoration(label),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          field(_hoursController, '小时'.tr, autofocus: true),
          const SizedBox(width: 12),
          field(_minutesController, '分钟'.tr),
          const SizedBox(width: 12),
          field(_secondsController, '秒'.tr),
        ],
      ),
    );
  }
}

/// 秒级滚轮（时:分:秒）
class _SecondPickerSheet extends StatefulWidget {
  final int initialSeconds;
  final String title;

  const _SecondPickerSheet({required this.initialSeconds, required this.title});

  @override
  State<_SecondPickerSheet> createState() => _SecondPickerSheetState();
}

class _SecondPickerSheetState extends State<_SecondPickerSheet> {
  late int _hours;
  late int _minutes;
  late int _seconds;
  late FixedExtentScrollController _hourCtrl;
  late FixedExtentScrollController _minuteCtrl;
  late FixedExtentScrollController _secondCtrl;

  static const _maxHours = 100; // 0-99

  @override
  void initState() {
    super.initState();
    final initial = widget.initialSeconds;
    _hours = initial ~/ 3600;
    _minutes = (initial % 3600) ~/ 60;
    _seconds = initial % 60;
    _hourCtrl = FixedExtentScrollController(initialItem: _hours);
    _minuteCtrl = FixedExtentScrollController(initialItem: _minutes);
    _secondCtrl = FixedExtentScrollController(initialItem: _seconds);
  }

  @override
  void dispose() {
    _hourCtrl.dispose();
    _minuteCtrl.dispose();
    _secondCtrl.dispose();
    super.dispose();
  }

  int get _totalSeconds => _hours * 3600 + _minutes * 60 + _seconds;

  String _formatDisplay() {
    if (_totalSeconds == 0) return '未设置'.tr;
    final parts = <String>[];
    if (_hours > 0) parts.add('{h}小时'.trf({'h': _hours}));
    if (_minutes > 0) parts.add('{m}分'.trf({'m': _minutes}));
    if (_seconds > 0) parts.add('{s}秒'.trf({'s': _seconds}));
    return parts.join('');
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 32,
                height: 3,
                decoration: BoxDecoration(
                  color: colors.onSurface.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context, null),
                  child: Text('取消'.tr,
                      style: TextStyle(
                          fontSize: 14,
                          color: colors.onSurface.withValues(alpha: 0.6))),
                ),
                Expanded(
                  child: Center(
                    child: Text(widget.title.tr,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface)),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, _totalSeconds),
                  child: Text('确定'.tr,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: colors.primary)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _formatDisplay(),
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 200,
              child: Row(
                children: [
                  Expanded(
                    child: _buildWheel(
                      controller: _hourCtrl,
                      itemCount: _maxHours,
                      suffix: '时',
                      onChanged: (i) => setState(() => _hours = i),
                    ),
                  ),
                  Expanded(
                    child: _buildWheel(
                      controller: _minuteCtrl,
                      itemCount: 60,
                      suffix: '分',
                      onChanged: (i) => setState(() => _minutes = i),
                    ),
                  ),
                  Expanded(
                    child: _buildWheel(
                      controller: _secondCtrl,
                      itemCount: 60,
                      suffix: '秒',
                      onChanged: (i) => setState(() => _seconds = i),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWheel({
    required FixedExtentScrollController controller,
    required int itemCount,
    required String suffix,
    required ValueChanged<int> onChanged,
  }) {
    final colors = Theme.of(context).colorScheme;
    return CupertinoPicker(
      scrollController: controller,
      itemExtent: 36,
      onSelectedItemChanged: onChanged,
      children: List.generate(itemCount, (i) {
        return Center(
          child: Text(
            '{n} {suffix}'.trf({'n': i, 'suffix': suffix.tr}),
            style: TextStyle(fontSize: 16, color: colors.onSurface),
          ),
        );
      }),
    );
  }
}

class _ManualDurationFields extends StatefulWidget {
  final int initialMinutes;
  final bool showDays;

  const _ManualDurationFields({
    super.key,
    required this.initialMinutes,
    required this.showDays,
  });

  @override
  State<_ManualDurationFields> createState() => _ManualDurationFieldsState();
}

class _ManualDurationFieldsState extends State<_ManualDurationFields> {
  late final TextEditingController _daysController;
  late final TextEditingController _hoursController;
  late final TextEditingController _minutesController;

  int get totalMinutes {
    final days = int.tryParse(_daysController.text.trim()) ?? 0;
    final hours = int.tryParse(_hoursController.text.trim()) ?? 0;
    final minutes = int.tryParse(_minutesController.text.trim()) ?? 0;
    return days * 1440 + hours * 60 + minutes;
  }

  @override
  void initState() {
    super.initState();
    final days = widget.showDays ? widget.initialMinutes ~/ 1440 : 0;
    final hours = widget.showDays
        ? (widget.initialMinutes % 1440) ~/ 60
        : widget.initialMinutes ~/ 60;
    final minutes = widget.initialMinutes % 60;
    _daysController = TextEditingController(text: days > 0 ? '$days' : '');
    _hoursController = TextEditingController(text: hours > 0 ? '$hours' : '');
    _minutesController =
        TextEditingController(text: minutes > 0 ? '$minutes' : '');
  }

  @override
  void dispose() {
    _daysController.dispose();
    _hoursController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    InputDecoration decoration(String label) => InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: colors.onSurface.withValues(alpha: 0.4)),
          filled: true,
          fillColor: colors.surfaceContainerHigh,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: colors.primary, width: 1),
          ),
        );

    Widget field(
      TextEditingController controller,
      String label, {
      bool autofocus = false,
    }) {
      return Expanded(
        child: TextField(
          controller: controller,
          autofocus: autofocus,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: TextStyle(fontSize: 15, color: colors.onSurface),
          decoration: decoration(label),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showDays) ...[
            field(_daysController, '天'.tr, autofocus: true),
            const SizedBox(width: 12),
          ],
          field(
            _hoursController,
            '小时'.tr,
            autofocus: !widget.showDays,
          ),
          const SizedBox(width: 12),
          field(_minutesController, '分钟'.tr),
        ],
      ),
    );
  }
}

class _DurationPickerSheet extends StatefulWidget {
  final int initialMinutes;
  final String title;
  final bool showDays;

  const _DurationPickerSheet({
    required this.initialMinutes,
    required this.title,
    required this.showDays,
  });

  @override
  State<_DurationPickerSheet> createState() => _DurationPickerSheetState();
}

class _DurationPickerSheetState extends State<_DurationPickerSheet> {
  late int _days;
  late int _hours;
  late int _minutes;
  late FixedExtentScrollController _dayCtrl;
  late FixedExtentScrollController _hourCtrl;
  late FixedExtentScrollController _minuteCtrl;

  static const _maxDays = 100; // 0-99
  static const _maxHours = 100; // 0-99

  @override
  void initState() {
    super.initState();
    final initial = widget.initialMinutes;
    if (widget.showDays) {
      _days = initial ~/ 1440;
      _hours = (initial % 1440) ~/ 60;
    } else {
      _days = 0;
      _hours = initial ~/ 60;
    }
    _minutes = initial % 60;
    _dayCtrl = FixedExtentScrollController(initialItem: _days);
    _hourCtrl = FixedExtentScrollController(initialItem: _hours);
    _minuteCtrl = FixedExtentScrollController(initialItem: _minutes);
  }

  @override
  void dispose() {
    _dayCtrl.dispose();
    _hourCtrl.dispose();
    _minuteCtrl.dispose();
    super.dispose();
  }

  int get _totalMinutes => _days * 1440 + _hours * 60 + _minutes;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 拖拽条
            Center(
              child: Container(
                width: 32,
                height: 3,
                decoration: BoxDecoration(
                  color: colors.onSurface.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            // 标题 + 操作按钮
            Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context, null),
                  child: Text('取消'.tr, style: TextStyle(fontSize: 14, color: colors.onSurface.withValues(alpha: 0.6))),
                ),
                Expanded(
                  child: Center(
                    child: Text(widget.title.tr, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: colors.onSurface)),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, _totalMinutes),
                  child: Text('确定'.tr, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: colors.primary)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // 时长显示
            Text(
              _formatDisplay(),
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: colors.onSurface),
            ),
            const SizedBox(height: 12),
            // 滚轮
            SizedBox(
              height: 200,
              child: Row(
                children: [
                  if (widget.showDays) ...[
                    // 天
                    Expanded(
                      child: _buildWheel(
                        controller: _dayCtrl,
                        itemCount: _maxDays,
                        suffix: '天',
                        onChanged: (i) => setState(() => _days = i),
                      ),
                    ),
                  ],
                  // 小时
                  Expanded(
                    child: _buildWheel(
                      controller: _hourCtrl,
                      itemCount: _maxHours,
                      suffix: '时',
                      onChanged: (i) => setState(() => _hours = i),
                    ),
                  ),
                  // 分隔：两列时用冒号，三列时各列自带文字后缀，无需分隔符
                  if (!widget.showDays)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 28),
                      child: Text(':', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: colors.onSurface.withValues(alpha: 0.4))),
                    ),
                  // 分钟
                  Expanded(
                    child: _buildWheel(
                      controller: _minuteCtrl,
                      itemCount: 60,
                      suffix: '分',
                      onChanged: (i) => setState(() => _minutes = i),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWheel({
    required FixedExtentScrollController controller,
    required int itemCount,
    required String suffix,
    required ValueChanged<int> onChanged,
  }) {
    final colors = Theme.of(context).colorScheme;
    return CupertinoPicker(
      scrollController: controller,
      itemExtent: 36,
      onSelectedItemChanged: onChanged,
      children: List.generate(itemCount, (i) {
        return Center(
          child: Text(
            '{n} {suffix}'.trf({'n': i, 'suffix': suffix.tr}),
            style: TextStyle(
              fontSize: 16,
              color: colors.onSurface,
            ),
          ),
        );
      }),
    );
  }

  String _formatDisplay() {
    if (_totalMinutes == 0) return '未设置'.tr;
    final parts = <String>[];
    if (_days > 0) parts.add('{n} 天'.trf({'n': _days}));
    if (_hours > 0) parts.add('{n} 小时'.trf({'n': _hours}));
    if (_minutes > 0) parts.add('{n} 分'.trf({'n': _minutes}));
    return parts.join(' ');
  }
}
