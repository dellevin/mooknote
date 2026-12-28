import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';

/// Lightweight highlighting only; never evaluates the user's script.
class LocalRuleCodeController extends TextEditingController {
  LocalRuleCodeController({super.text});

  static final _tokens = RegExp(
    r'''//[^\n]*|/\*[\s\S]*?\*/|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|`(?:\\.|[^`\\])*`|\b(?:async|await|break|case|catch|const|continue|default|delete|else|false|finally|for|function|if|in|let|new|null|of|return|switch|throw|true|try|typeof|undefined|var|while)\b|\b\d+(?:\.\d+)?\b''',
  );

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (withComposing &&
        value.isComposingRangeValid &&
        !value.composing.isCollapsed) {
      return super.buildTextSpan(
          context: context, style: style, withComposing: withComposing);
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final spans = <TextSpan>[];
    var end = 0;
    for (final match in _tokens.allMatches(text)) {
      if (match.start > end) {
        spans.add(TextSpan(text: text.substring(end, match.start)));
      }
      final token = match.group(0)!;
      final Color color;
      if (token.startsWith('/')) {
        color = Theme.of(context).colorScheme.onSurfaceVariant;
      } else if (token.startsWith('"') ||
          token.startsWith("'") ||
          token.startsWith('`')) {
        color = dark ? const Color(0xffa5d6a7) : const Color(0xff2e6b38);
      } else if (RegExp(r'^\d').hasMatch(token)) {
        color = dark ? const Color(0xffffcc80) : const Color(0xff945500);
      } else {
        color = dark ? const Color(0xff90caf9) : const Color(0xff245da8);
      }
      spans.add(TextSpan(text: token, style: TextStyle(color: color)));
      end = match.end;
    }
    spans.add(TextSpan(text: text.substring(end)));
    return TextSpan(style: style, children: spans);
  }
}

class LocalRuleCodeEditor extends StatefulWidget {
  const LocalRuleCodeEditor(
      {super.key, required this.controller, this.enabled = true});

  final LocalRuleCodeController controller;
  final bool enabled;

  @override
  State<LocalRuleCodeEditor> createState() => _LocalRuleCodeEditorState();
}

class _LocalRuleCodeEditorState extends State<LocalRuleCodeEditor> {
  final _focus = FocusNode();
  final _vertical = ScrollController();
  final _gutter = ScrollController();
  final _horizontal = ScrollController();
  final _undo = UndoHistoryController();

  @override
  void initState() {
    super.initState();
    _vertical.addListener(_syncGutter);
  }

  void _syncGutter() {
    if (_gutter.hasClients && _vertical.hasClients) {
      _gutter.jumpTo(
          _vertical.offset.clamp(0.0, _gutter.position.maxScrollExtent));
    }
  }

  void _insert(String text, {int? caret}) {
    final controller = widget.controller;
    final selection = controller.selection;
    final start = selection.isValid ? selection.start : controller.text.length;
    final end = selection.isValid ? selection.end : start;
    controller.value = TextEditingValue(
      text: controller.text.replaceRange(start, end, text),
      selection:
          TextSelection.collapsed(offset: start + (caret ?? text.length)),
    );
    _focus.requestFocus();
  }

  void _move(int direction) {
    final controller = widget.controller;
    final selection = controller.selection;
    final offset =
        selection.isValid ? selection.extentOffset : controller.text.length;
    // Move by Unicode characters, not half of a UTF-16 surrogate pair.
    final before = controller.text.substring(0, offset);
    final after = controller.text.substring(offset);
    final step = direction < 0
        ? (before.isEmpty ? 0 : before.characters.last.length)
        : (after.isEmpty ? 0 : after.characters.first.length);
    controller.selection =
        TextSelection.collapsed(offset: offset + direction * step);
    _focus.requestFocus();
  }

  Widget _button(IconData icon, String label, VoidCallback? action) {
    return IconButton(
      tooltip: label.tr,
      onPressed: widget.enabled ? action : null,
      icon: Icon(icon, size: 20),
    );
  }

  @override
  void dispose() {
    _vertical.removeListener(_syncGutter);
    _vertical.dispose();
    _gutter.dispose();
    _horizontal.dispose();
    _focus.dispose();
    _undo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final scale = MediaQuery.textScalerOf(context);
    final style = TextStyle(
        fontFamily: 'monospace',
        fontSize: 14,
        height: 1.6,
        color: colors.onSurface);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (context, value, _) {
        final lines = value.text.split('\n');
        final offset =
            value.selection.isValid ? value.selection.extentOffset : 0;
        final preceding = value.text.substring(0, offset);
        final line = '\n'.allMatches(preceding).length + 1;
        final column = offset - preceding.lastIndexOf('\n');
        final painter = TextPainter(
          text: TextSpan(
              text: value.text.isEmpty ? ' ' : value.text, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scale,
        )..layout();
        final codeWidth = painter.width + 40;
        final lineHeight = painter.preferredLineHeight;
        painter.dispose();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _syncGutter();
        });
        return Column(
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: math.max(44,
                        scale.scale(9) * lines.length.toString().length + 20),
                    color: colors.surfaceContainerLow,
                    child: SingleChildScrollView(
                      controller: _gutter,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Column(
                        children: List.generate(
                            lines.length,
                            (index) => SizedBox(
                                  height: lineHeight,
                                  child: Align(
                                    alignment: Alignment.topRight,
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 10),
                                      child: Text('${index + 1}',
                                          style: style.copyWith(
                                            color: index + 1 == line
                                                ? colors.primary
                                                : colors.outline,
                                          )),
                                    ),
                                  ),
                                )),
                      ),
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(builder: (context, constraints) {
                      return Scrollbar(
                        controller: _horizontal,
                        child: SingleChildScrollView(
                          controller: _horizontal,
                          scrollDirection: Axis.horizontal,
                          child: SizedBox(
                            width: math.max(constraints.maxWidth, codeWidth),
                            height: constraints.maxHeight,
                            child: TextField(
                              controller: widget.controller,
                              focusNode: _focus,
                              undoController: _undo,
                              scrollController: _vertical,
                              readOnly: !widget.enabled,
                              expands: true,
                              maxLines: null,
                              minLines: null,
                              style: style,
                              strutStyle: const StrutStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 14,
                                  height: 1.6,
                                  forceStrutHeight: true),
                              textDirection: TextDirection.ltr,
                              textAlignVertical: TextAlignVertical.top,
                              keyboardType: TextInputType.multiline,
                              autocorrect: false,
                              enableSuggestions: false,
                              smartDashesType: SmartDashesType.disabled,
                              smartQuotesType: SmartQuotesType.disabled,
                              decoration: const InputDecoration(
                                filled: false,
                                isDense: true,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding:
                                    EdgeInsets.fromLTRB(12, 16, 20, 16),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colors.outlineVariant),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(children: [
                Text('JavaScript',
                    style: TextStyle(
                        fontSize: 11, color: colors.onSurfaceVariant)),
                const Spacer(),
                Text(
                    '行 {line} · 列 {column}'
                        .trf({'line': line, 'column': column}),
                    style: TextStyle(
                        fontSize: 11, color: colors.onSurfaceVariant)),
              ]),
            ),
            // Keep the IME and selection intact when tapping the accessory bar.
            TextFieldTapRegion(
              child: Material(
                color: colors.surfaceContainerLow,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(children: [
                    ValueListenableBuilder<UndoHistoryValue>(
                      valueListenable: _undo,
                      builder: (context, history, _) => Row(children: [
                        _button(Icons.undo_rounded, '撤销',
                            history.canUndo ? _undo.undo : null),
                        _button(Icons.redo_rounded, '重做',
                            history.canRedo ? _undo.redo : null),
                      ]),
                    ),
                    _button(Icons.format_indent_increase, '插入缩进',
                        () => _insert('  ')),
                    _button(Icons.chevron_left, '光标左移', () => _move(-1)),
                    _button(Icons.chevron_right, '光标右移', () => _move(1)),
                    for (final symbol in [
                      '{}',
                      '()',
                      '[]',
                      "''",
                      '""',
                      ';',
                      ':',
                      '.',
                      '=',
                      '/',
                      '\$'
                    ])
                      TextButton(
                        style: TextButton.styleFrom(
                            minimumSize: const Size(44, 48),
                            padding:
                                const EdgeInsets.symmetric(horizontal: 10)),
                        onPressed: widget.enabled
                            ? () => _insert(symbol,
                                caret: symbol.length == 2 ? 1 : null)
                            : null,
                        child: Text(symbol,
                            style: const TextStyle(
                                fontFamily: 'monospace', fontSize: 16)),
                      ),
                    _button(
                        Icons.keyboard_hide_outlined, '收起键盘', _focus.unfocus),
                  ]),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
