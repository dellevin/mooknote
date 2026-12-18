import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_quill/quill_delta.dart' show Delta;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown_quill/markdown_quill.dart';
import '../l10n/app_strings.dart';
import '../utils/note_markdown_codec.dart';
import 'edit_sheets.dart';
import 'fade_in_local_image.dart';

/// 所见即所得正文；由页面统一滚动，Markdown 仅用于读写已有数据。
class NoteEditor extends StatefulWidget {
  final String? initialContent;
  final ValueChanged<String>? onContentChanged;
  final VoidCallback? onSelectionChanged;
  final String placeholder;

  const NoteEditor({
    super.key,
    this.initialContent,
    this.onContentChanged,
    this.onSelectionChanged,
    this.placeholder = 'MookNote记录生活中的每一份思考与感动。',
  });

  @override
  State<NoteEditor> createState() => NoteEditorState();
}

class NoteEditorState extends State<NoteEditor> {
  late quill.QuillController _controller;
  final _focusNode = FocusNode();
  final _scrollController = ScrollController();
  StreamSubscription<quill.DocChange>? _changes;
  Timer? _changeTimer;
  late String _markdown;
  late Delta _encodedDelta;
  TextEditingController? _sourceController;

  bool get isReady => _sourceController == null;
  bool get canUndo => _controller.hasUndo;
  bool get canRedo => _controller.hasRedo;
  int get characterCount => (_sourceController?.text ??
          _controller.document.toPlainText().replaceAll('￼', ''))
      .trim()
      .characters
      .length;

  static final _formats = <String, quill.Attribute>{
    'bold': quill.Attribute.bold,
    'italic': quill.Attribute.italic,
    'strike': quill.Attribute.strikeThrough,
    'bullet': quill.Attribute.ul,
    'ordered': quill.Attribute.ol,
    'check': quill.Attribute.unchecked,
    'quote': quill.Attribute.blockQuote,
    'code': quill.Attribute.inlineCode,
    'codeBlock': quill.Attribute.codeBlock,
  };

  @override
  void initState() {
    super.initState();
    _markdown = widget.initialContent ?? '';
    _controller = quill.QuillController(
      document: NoteMarkdownCodec.decode(_markdown),
      selection: const TextSelection.collapsed(offset: 0),
    );
    _encodedDelta = _controller.document.toDelta();
    if (!NoteMarkdownCodec.canEditRichText(_markdown, _controller.document)) {
      _sourceController = TextEditingController(text: _markdown);
    }
    _controller.addListener(_selectionChanged);
    _changes = _controller.document.changes.listen((_) {
      _changeTimer?.cancel();
      // 不在每次输入、选区变化或中文组词时转换整篇 Markdown。
      _changeTimer = Timer(const Duration(milliseconds: 200), () {
        if (mounted) widget.onContentChanged?.call(_currentMarkdown());
      });
    });
  }

  void _selectionChanged() => widget.onSelectionChanged?.call();

  String _currentMarkdown() {
    if (_sourceController != null) return _sourceController!.text;
    // Document.changes is asynchronous; compare the current Delta so an
    // immediate save cannot miss input waiting for that stream's next event.
    final delta = _controller.document.toDelta();
    if (delta != _encodedDelta) {
      _markdown = NoteMarkdownCodec.encode(_controller.document);
      _encodedDelta = delta;
    }
    return _markdown;
  }

  String get markdown => _currentMarkdown();

  Future<String> getValue() async => markdown;

  bool isActive(String format) {
    if (!isReady) return false;
    final attributes = _controller.getSelectionStyle().attributes;
    if (format == 'heading') {
      return attributes[quill.Attribute.header.key]?.value != null;
    }
    final attribute = _formats[format]!;
    final value = attributes[attribute.key]?.value;
    if (format == 'check') return value == 'checked' || value == 'unchecked';
    return value == attribute.value;
  }

  void toggleFormat(String format) {
    final attribute = _formats[format]!;
    _controller.formatSelection(
        isActive(format) ? quill.Attribute.clone(attribute, null) : attribute);
    _focusNode.requestFocus();
  }

  void cycleHeading() {
    final level = _controller
            .getSelectionStyle()
            .attributes[quill.Attribute.header.key]
            ?.value as int? ??
        0;
    _controller.formatSelection(
        quill.HeaderAttribute(level: level >= 3 ? null : level + 1));
    _focusNode.requestFocus();
  }

  void undo() {
    _controller.undo();
    _focusNode.requestFocus();
  }

  void redo() {
    _controller.redo();
    _focusNode.requestFocus();
  }

  Future<void> editLink() async {
    final selection = _controller.selection;
    final current = _controller
        .getSelectionStyle()
        .attributes[quill.Attribute.link.key]
        ?.value as String?;
    final url = await TextEditSheet.show(
        context: context,
        title: '链接'.tr,
        initialText: current ?? '',
        hintText: '请输入链接地址'.tr,
        compact: true);
    if (!mounted) return;
    _controller.updateSelection(selection, quill.ChangeSource.local);
    if (url != null) {
      final value = url.trim();
      if (selection.isCollapsed && value.isNotEmpty) {
        _controller.replaceText(
            selection.start,
            0,
            value,
            TextSelection(
                baseOffset: selection.start,
                extentOffset: selection.start + value.length));
      }
      _controller
          .formatSelection(quill.LinkAttribute(value.isEmpty ? null : value));
    }
    _focusNode.requestFocus();
  }

  void insertDivider() {
    final selection = _controller.selection;
    _controller.replaceText(
        selection.start,
        selection.end - selection.start,
        const quill.BlockEmbed('divider', 'hr'),
        TextSelection.collapsed(offset: selection.start + 1));
    _focusNode.requestFocus();
  }

  @override
  void dispose() {
    _changeTimer?.cancel();
    _sourceController?.dispose();
    _changes?.cancel();
    _controller.removeListener(_selectionChanged);
    _controller.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (_sourceController != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('此笔记含复杂格式，使用 Markdown 编辑以保留原内容'.tr,
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
          const SizedBox(height: 8),
          TextField(
              controller: _sourceController,
              style: TextStyle(fontSize: 14, height: 1.7, color: colors.onSurface),
              minLines: 8,
              maxLines: null,
              decoration: const InputDecoration(border: InputBorder.none),
              onChanged: (text) => widget.onContentChanged?.call(text)),
        ]),
      );
    }
    return Localizations.override(
      context: context,
      delegates: const [quill.FlutterQuillLocalizations.delegate],
      child: quill.QuillEditor(
        controller: _controller,
        focusNode: _focusNode,
        scrollController: _scrollController,
        config: quill.QuillEditorConfig(
          scrollable: false,
          minHeight: 200,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          placeholder: widget.placeholder.tr,
          customStyles: quill.DefaultStyles(
            placeHolder: quill.DefaultTextBlockStyle(
              TextStyle(fontSize: 14, height: 1.7,
                  color: colors.onSurface.withValues(alpha: 0.4)),
              const quill.HorizontalSpacing(0, 0),
              const quill.VerticalSpacing(0, 6),
              const quill.VerticalSpacing(0, 0),
              null,
            ),
            paragraph: quill.DefaultTextBlockStyle(
              TextStyle(fontSize: 14, height: 1.7, color: colors.onSurface),
              const quill.HorizontalSpacing(0, 0),
              const quill.VerticalSpacing(0, 6),
              const quill.VerticalSpacing(0, 0),
              null,
            ),
          ),
          embedBuilders: const [
            _NoteEmbedBuilder('note-image'),
            _NoteEmbedBuilder('image'),
            _NoteEmbedBuilder('divider'),
            _NoteEmbedBuilder(EmbeddableTable.tableType),
          ],
        ),
      ),
    );
  }
}

class _NoteEmbedBuilder extends quill.EmbedBuilder {
  const _NoteEmbedBuilder(this.key);
  @override
  final String key;

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    final data = embedContext.node.value.data as String;
    if (key == 'divider') {
      return const Padding(
          padding: EdgeInsets.symmetric(vertical: 12), child: Divider());
    }
    if (key == EmbeddableTable.tableType) return MarkdownBody(data: data);
    final path = key == 'note-image'
        ? (jsonDecode(data) as Map)['src'] as String?
        : data;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child:
              FadeInLocalImage(path: path, height: 220, fit: BoxFit.contain)),
    );
  }
}
