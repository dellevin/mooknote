import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_strings.dart';
import '../../models/online_complete.dart';
import '../../services/online_complete_service.dart';
import '../../utils/toast_util.dart';
import '../../widgets/app_overlay.dart';

/// 打开「在线补全」入口弹层：粘贴链接或输入名称，选择搜索来源
Future<OnlineCompleteRequest?> showOnlineCompleteSheet(
  BuildContext context, {
  required String mediaType,
  String initialText = '',
}) {
  final colors = Theme.of(context).colorScheme;
  return appModalBottomSheet<OnlineCompleteRequest>(
    context: context,
    isScrollControlled: true,
    backgroundColor: colors.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) =>
        _OnlineCompleteSheet(mediaType: mediaType, initialText: initialText),
  );
}

class _OnlineCompleteSheet extends StatefulWidget {
  const _OnlineCompleteSheet({
    required this.mediaType,
    required this.initialText,
  });

  final String mediaType;

  /// 默认填入的当前条目名称
  final String initialText;

  @override
  State<_OnlineCompleteSheet> createState() => _OnlineCompleteSheetState();
}

class _OnlineCompleteSheetState extends State<_OnlineCompleteSheet> {
  late final _controller = TextEditingController.fromValue(
    TextEditingValue(
      text: widget.initialText,
      selection: TextSelection.collapsed(offset: widget.initialText.length),
    ),
  );
  late final List<OnlineCompleteSource> _sources =
      OnlineCompleteService.instance.sourcesFor(widget.mediaType);
  late final Set<String> _selected = {for (final s in _sources) s.id};

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _hint => switch (widget.mediaType) {
        'movie' => '输入影视名称',
        'person' => '输入人物名称',
        'book' => '粘贴链接，或输入书名',
        _ => '粘贴链接，或输入游戏名',
      };

  String get _linkHint => switch (widget.mediaType) {
        'movie' => '影视链接暂不支持，请直接搜索',
        'person' => '通过 TMDB 搜索，选择人物后勾选要填入的资料',
        'book' => '支持豆瓣书籍、微信读书链接',
        _ => '支持 Steam、豆瓣游戏链接',
      };

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final isLink = RegExp(r'https?://').hasMatch(text);
    if ((!isLink || widget.mediaType == 'person') && _selected.isEmpty) {
      ToastUtil.show(context, '请选择至少一个来源'.tr);
      return;
    }
    Navigator.of(context).pop(OnlineCompleteRequest(
      keyword: text,
      sourceIds: _selected.toList(),
      isLink: isLink && widget.mediaType != 'person',
    ));
  }

  /// 清空当前名称并粘贴剪切板内容
  Future<void> _pasteFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      final text = data?.text?.trim() ?? '';
      if (text.isEmpty) {
        ToastUtil.show(context, '剪切板为空'.tr);
        return;
      }
      setState(() {
        _controller.text = text;
        _controller.selection = TextSelection.collapsed(offset: text.length);
      });
      FocusManager.instance.primaryFocus?.unfocus();
    } catch (_) {
      if (mounted) ToastUtil.show(context, '粘贴失败，请重试'.tr);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: colors.onSurface.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.auto_fix_high_rounded,
                        size: 19, color: colors.onPrimaryContainer),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('在线补全'.tr,
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: colors.onSurface)),
                        const SizedBox(height: 2),
                        Text((widget.mediaType == 'person'
                                ? '只填入编辑表单，保存后生效'
                                : '可搜索或粘贴分享链接，只更新当前条目').tr,
                            style: TextStyle(
                                fontSize: 11,
                                color:
                                    colors.onSurface.withValues(alpha: 0.45))),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _controller,
                autofocus: true,
                style: TextStyle(fontSize: 14, color: colors.onSurface),
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => _submit(),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: _hint.tr,
                  hintStyle: TextStyle(
                      fontSize: 13,
                      color: colors.onSurface.withValues(alpha: 0.3)),
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  filled: true,
                  fillColor: colors.surfaceContainerHigh,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: colors.primary.withValues(alpha: 0.35),
                      width: 1,
                    ),
                  ),
                  suffixIcon: IconButton(
                    tooltip: '粘贴剪切板'.tr,
                    onPressed: _pasteFromClipboard,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.content_paste_rounded,
                        size: 18,
                        color: colors.onSurface.withValues(alpha: 0.45)),
                  ),
                  suffixIconConstraints:
                      const BoxConstraints(minWidth: 40, minHeight: 36),
                ),
              ),
              const SizedBox(height: 8),
              Text(_linkHint.tr,
                  style: TextStyle(
                      fontSize: 11,
                      color: colors.onSurface.withValues(alpha: 0.4))),
              if (_sources.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('搜索来源'.tr,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface.withValues(alpha: 0.7))),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final source in _sources)
                      FilterChip(
                        label: Text(source.label.tr,
                            style: const TextStyle(fontSize: 12)),
                        selected: _selected.contains(source.id),
                        onSelected: (value) => setState(() {
                          value
                              ? _selected.add(source.id)
                              : _selected.remove(source.id);
                        }),
                        visualDensity: VisualDensity.compact,
                        selectedColor: colors.primary.withValues(alpha: 0.15),
                        checkmarkColor: colors.primary,
                      ),
                  ],
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text('暂无可用搜索来源，可在设置中启用'.tr,
                      style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurface.withValues(alpha: 0.4))),
                ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _controller.text.trim().isEmpty ? null : _submit,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text('继续'.tr,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
