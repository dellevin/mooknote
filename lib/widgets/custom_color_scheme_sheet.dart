import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../l10n/app_strings.dart';
import '../providers/app_provider.dart';
import '../utils/theme/app_theme.dart';
import 'app_overlay.dart';

String _hex(Color color) =>
    color.toARGB32().toRadixString(16).substring(2).toUpperCase();

Future<void> showCustomColorSchemeEditor(BuildContext context) {
  final provider = context.read<AppProvider>();
  return appModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (_) => _ColorSchemeEditor(
      primary: provider.customPrimaryColor,
      secondary: provider.customSecondaryColor,
    ),
  );
}

class _ColorSchemeEditor extends StatefulWidget {
  final Color primary;
  final Color secondary;
  const _ColorSchemeEditor({required this.primary, required this.secondary});
  @override
  State<_ColorSchemeEditor> createState() => _ColorSchemeEditorState();
}

class _ColorSchemeEditorState extends State<_ColorSchemeEditor> {
  late Color _primary = widget.primary;
  late Color _secondary = widget.secondary;
  bool _saving = false;
  bool _saveFailed = false;

  Future<void> _pick(bool primary) async {
    final result = await appDialog<Color>(
      context: context,
      builder: (_) => _ColorPicker(color: primary ? _primary : _secondary),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (primary) {
        _primary = result;
      } else {
        _secondary = result;
      }
    });
  }

  Future<void> _save() async {
    final provider = context.read<AppProvider>();
    setState(() => _saving = true);
    final saved = await provider.applyCustomColorScheme(_primary, _secondary);
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context);
    } else {
      setState(() {
        _saving = false;
        _saveFailed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(
                child: Text('自定义配色'.tr,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w600))),
            IconButton(
                tooltip: '关闭'.tr,
                onPressed: _saving ? null : () => Navigator.pop(context),
                icon: const Icon(Icons.close)),
          ]),
          const SizedBox(height: 8),
          Text('颜色会自动适配浅色与深色，保证文字清晰'.tr,
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
                child: _PalettePreview(
                    scheme: AppTheme.customScheme(
                        Brightness.light, _primary, _secondary))),
            const SizedBox(width: 12),
            Expanded(
                child: _PalettePreview(
                    scheme: AppTheme.customScheme(
                        Brightness.dark, _primary, _secondary))),
          ]),
          const SizedBox(height: 16),
          _colorRow('主色'.tr, _primary, true),
          _colorRow('辅助色'.tr, _secondary, false),
          if (_saveFailed)
            Text('保存失败，请重试'.tr, style: TextStyle(color: colors.error)),
          const SizedBox(height: 16),
          SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text('保存并应用'.tr),
              )),
        ]),
      ),
    );
  }

  Widget _colorRow(String label, Color color, bool primary) => ListTile(
        key: ValueKey(primary ? 'custom-primary' : 'custom-secondary'),
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        subtitle: Text('#${_hex(color)}'),
        leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border:
                    Border.all(color: Theme.of(context).colorScheme.outline))),
        trailing: const Icon(Icons.edit_outlined, size: 20),
        onTap: _saving ? null : () => _pick(primary),
      );
}

class _PalettePreview extends StatelessWidget {
  final ColorScheme scheme;
  const _PalettePreview({required this.scheme});

  @override
  Widget build(BuildContext context) => Container(
        key: ValueKey('custom-preview-${scheme.brightness.name}'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.outlineVariant)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text((scheme.brightness == Brightness.light ? '浅色模式' : '深色模式').tr,
              style: TextStyle(fontSize: 12, color: scheme.onSurface)),
          const SizedBox(height: 12),
          for (final entry in [
            ('主色', scheme.primary, scheme.onPrimary),
            ('辅助色', scheme.secondary, scheme.onSecondary),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: DecoratedBox(
                decoration: BoxDecoration(
                    color: entry.$2, borderRadius: BorderRadius.circular(8)),
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(entry.$1.tr,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: entry.$3))),
              ),
            ),
        ]),
      );
}

class _ColorPicker extends StatefulWidget {
  final Color color;
  const _ColorPicker({required this.color});
  @override
  State<_ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<_ColorPicker> {
  late Color _color = widget.color;
  late final TextEditingController _controller =
      TextEditingController(text: _hex(_color));
  bool _valid = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _update(Color color) => setState(() {
        _color = color;
        _controller.text = _hex(color);
        _valid = true;
      });

  @override
  Widget build(BuildContext context) {
    final value = _color.toARGB32();
    final channels = [(value >> 16) & 255, (value >> 8) & 255, value & 255];
    return AlertDialog(
      scrollable: true,
      title: Text('选择颜色'.tr),
      content: SizedBox(
          width: 320,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
                height: 40,
                decoration: BoxDecoration(
                    color: _color,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: Theme.of(context).colorScheme.outline))),
            const SizedBox(height: 16),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final color in [
                ...AppTheme.seedColors.skip(1),
                Colors.black,
                Colors.white
              ])
                Semantics(
                  button: true,
                  label: '#${_hex(color)}',
                  selected: _color.toARGB32() == color.toARGB32(),
                  child: InkWell(
                    onTap: () => _update(color),
                    borderRadius: BorderRadius.circular(22),
                    child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Center(
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color:
                                        Theme.of(context).colorScheme.outline)),
                          ),
                        )),
                  ),
                ),
            ]),
            for (var i = 0; i < 3; i++)
              Row(children: [
                Text(['R', 'G', 'B'][i]),
                Expanded(
                    child: Slider(
                  key: ValueKey('custom-color-channel-$i'),
                  value: channels[i].toDouble(),
                  max: 255,
                  divisions: 255,
                  label: '${channels[i]}',
                  onChanged: (value) {
                    final updated = [...channels]..[i] = value.round();
                    _update(Color.fromARGB(
                        255, updated[0], updated[1], updated[2]));
                  },
                )),
                SizedBox(
                    width: 26,
                    child: Text('${channels[i]}', textAlign: TextAlign.end)),
              ]),
            TextField(
              key: const ValueKey('custom-color-hex'),
              controller: _controller,
              maxLength: 6,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]'))
              ],
              decoration: InputDecoration(
                  labelText: '颜色代码'.tr,
                  prefixText: '#',
                  helperText: '请输入6位十六进制颜色代码'.tr,
                  helperMaxLines: 2,
                  counterText: ''),
              onChanged: (text) => setState(() {
                _valid = text.length == 6;
                if (_valid) {
                  _color = Color(0xFF000000 | int.parse(text, radix: 16));
                }
              }),
            ),
          ])),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: Text('取消'.tr)),
        FilledButton(
            onPressed: _valid ? () => Navigator.pop(context, _color) : null,
            child: Text('确定'.tr)),
      ],
    );
  }
}
