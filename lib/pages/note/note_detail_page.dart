import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../widgets/fade_in_local_image.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/detail_action_menu.dart';
import '../../widgets/note_paper_style.dart';
import '../../utils/user_prefs.dart';
import '../../models/data_models.dart';
import '../../utils/image_saver.dart';
import '../../widgets/image_rename_dialog.dart';
import 'note_share_page.dart';
import '../../widgets/app_overlay.dart';
import '../../l10n/app_strings.dart';

/// 笔记详情页
class NoteDetailPage extends StatefulWidget {
  final Note note;
  final bool embedded;

  const NoteDetailPage({super.key, required this.note, this.embedded = false});

  @override
  State<NoteDetailPage> createState() => _NoteDetailPageState();
}

class _NoteDetailPageState extends State<NoteDetailPage> {
  List<String> get _weekdays => [
    '周一'.tr, '周二'.tr, '周三'.tr, '周四'.tr, '周五'.tr, '周六'.tr, '周日'.tr,
  ];

  // ─── 编辑模式 ───
  late TextEditingController _titleCtrl;
  late TextEditingController _contentCtrl;
  Timer? _autoSaveTimer;
  late NotePaperStyle _paperStyle;

  @override
  void initState() {
    super.initState();
    _paperStyle = NotePaperStyle.values[UserPrefs().notePaperStyle];
    _titleCtrl = TextEditingController(text: widget.note.title);
    _contentCtrl = TextEditingController(text: widget.note.content);
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // 只订阅当前这一条：无关的 provider 变更不再重建整个详情页
    final note = context.select<AppProvider, Note?>(
      (p) => p.notes.where((n) => n.id == widget.note.id).firstOrNull,
    ) ?? widget.note;
    final contentAlign =
        context.select<AppProvider, int>((p) => p.noteContentAlign);

    return Scaffold(
      backgroundColor: _paperStyle.background(colors),
      appBar: AppBar(
        leading: widget.embedded ? const AppBackButton() : null,
        title: Text('笔记'.tr, style: TextStyle(fontSize: 15,
            fontWeight: FontWeight.w500, color: colors.onSurfaceVariant)),
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: _paperStyle.background(colors),
        actions: [
          IconButton(
            tooltip: '纸张样式'.tr,
            onPressed: _choosePaperStyle,
            icon: const Icon(Icons.style_outlined, size: 22),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Stack(
        children: [
          NotePaperSurface(
            style: _paperStyle,
            child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 768),
              child: ListView(
                key: const ValueKey('note-reading-scroll'),
                padding: EdgeInsets.fromLTRB(16, 8, 16,
                    112 + MediaQuery.paddingOf(context).bottom),
                children: [
                  if (note.title.trim().isNotEmpty) ...[
                    Text(note.title.trim(), key: const ValueKey('note-reading-title'),
                        style: TextStyle(fontSize: 22, height: 1.35,
                            letterSpacing: -0.5, fontWeight: FontWeight.w700,
                            color: colors.onSurface)),
                    const SizedBox(height: 10),
                  ],
                  _buildMetadata(note, colors),
                  if (note.tags.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _buildTagRow(note.tags),
                  ],
                  const SizedBox(height: 14),
                  Divider(height: 1, color: colors.outlineVariant.withValues(alpha: 0.5)),
                  const SizedBox(height: 14),
                  MarkdownBody(
                    data: note.content,
                    blockSyntaxes: const [
                      _NoteUnorderedTaskSyntax(),
                      _NoteOrderedTaskSyntax(),
                    ],
                    styleSheet: _buildMarkdownStyleSheet(colors, contentAlign),
                    builders: contentAlign == 1
                        ? {'p': _DistributedParagraphBuilder(colors)} : const {},
                    // ignore: deprecated_member_use
                    imageBuilder: (uri, title, alt) => _buildMarkdownImage(uri, note),
                  ),
                  if (note.images.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _buildInlineImageGrid(note.images),
                  ],
                ],
              ),
            ),
          ),
          ),

          Positioned(
            right: 16,
            bottom: 24 + MediaQuery.paddingOf(context).bottom,
            child: DetailActionMenu(
              onEdit: () => _navigateToEdit(context),
              onDelete: () => _showDeleteDialog(context),
              onShare: _shareNote,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _choosePaperStyle() async {
    final selected = await showNotePaperStyleSheet(context, _paperStyle);
    if (!mounted || selected == null || selected == _paperStyle) return;
    setState(() => _paperStyle = selected);
    await UserPrefs().setNotePaperStyle(selected.index);
  }

  Widget _buildMetadata(Note note, ColorScheme colors) {
    final date = note.createdAt;
    final day = '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
    final time = '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    return DefaultTextStyle(
      style: TextStyle(fontSize: 11, height: 1.5, color: colors.onSurfaceVariant),
      child: Wrap(spacing: 12, runSpacing: 4, children: [
        Text('$day ${_weekdays[date.weekday - 1]}'),
        Text(time),
        Text('{n} 字'.trf({'n': note.content.length})),
      ]),
    );
  }

  Widget _buildTagRow(List<String> tags) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: tags.map((tag) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.5)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(tag, style: TextStyle(fontSize: 11, height: 1.4,
            color: colors.onSurfaceVariant)),
      )).toList(),
    );
  }

  /// 单图单独展示，多图保持一行三张。
  Widget _buildInlineImageGrid(List<String> images) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(builder: (context, constraints) {
      final columns = images.length == 1 ? 1 : 3;
      final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (var index = 0; index < images.length; index++)
          SizedBox(
            width: width,
            child: AspectRatio(
              aspectRatio: images.length == 1 ? 1.5 : 1,
              child: Material(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _showImagePreview(images, index),
                  child: FadeInLocalImage(
                    path: images[index], fit: BoxFit.cover,
                    errorWidget: Center(child: Icon(Icons.broken_image_outlined,
                        color: colors.onSurfaceVariant)),
                  ),
                ),
              ),
            ),
          ),
      ]);
    });
  }

  MarkdownStyleSheet _buildMarkdownStyleSheet(
      ColorScheme colors, int contentAlign) {
    return MarkdownStyleSheet(
      textAlign: switch (contentAlign) {
        1 => WrapAlignment.spaceBetween,
        2 => WrapAlignment.end,
        _ => WrapAlignment.start,
      },
      blockSpacing: 10,
      h1: TextStyle(fontSize: 22, height: 1.4, fontWeight: FontWeight.w700, color: colors.onSurface),
      h2: TextStyle(fontSize: 19, height: 1.45, fontWeight: FontWeight.w600, color: colors.onSurface),
      h3: TextStyle(fontSize: 17, height: 1.5, fontWeight: FontWeight.w600, color: colors.onSurface),
      h4: TextStyle(fontSize: 15, height: 1.5, fontWeight: FontWeight.w600, color: colors.onSurface),
      p: TextStyle(fontSize: 14, height: 1.65, color: colors.onSurface.withValues(alpha: 0.88)),
      code: TextStyle(fontSize: 12, height: 1.6, color: colors.onSurface,
          backgroundColor: colors.surfaceContainerLow, fontFamily: 'monospace'),
      codeblockDecoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(12),
      ),
      codeblockPadding: const EdgeInsets.all(12),
      blockquote: TextStyle(fontSize: 14, height: 1.65, color: colors.onSurfaceVariant),
      blockquoteDecoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(left: BorderSide(color: colors.outlineVariant, width: 3)),
      ),
      blockquotePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      listBullet: TextStyle(fontSize: 14, height: 1.65, color: colors.onSurfaceVariant),
      listIndent: 22,
      a: TextStyle(color: colors.primary, decoration: TextDecoration.underline,
          decorationColor: colors.primary.withValues(alpha: 0.4)),
      tableHead: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: colors.onSurface),
      tableBody: TextStyle(fontSize: 14, height: 1.6, color: colors.onSurfaceVariant),
      tableBorder: TableBorder.all(color: colors.outlineVariant, width: 0.5),
      tableColumnWidth: const FlexColumnWidth(),
      tableCellsDecoration: BoxDecoration(color: colors.surfaceContainerLow),
      tablePadding: const EdgeInsets.all(8),
      horizontalRuleDecoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.outlineVariant, width: 0.5))),
      strong: TextStyle(fontWeight: FontWeight.w600, color: colors.onSurface),
      em: const TextStyle(fontStyle: FontStyle.italic),
      del: TextStyle(decoration: TextDecoration.lineThrough, color: colors.onSurfaceVariant),
    );
  }

  Widget _buildMarkdownImage(Uri uri, Note note) {
    var path = uri.toString();
    if (path.isEmpty) return const SizedBox.shrink();
    for (final imgPath in note.images) {
      if (imgPath.contains(path) || path.contains(imgPath)) {
        path = imgPath;
        break;
      }
    }
    if (uri.scheme == 'file') path = uri.toFilePath();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: GestureDetector(
          onTap: () => _showImagePreview([path], 0),
          child: FadeInLocalImage(path: path, fit: BoxFit.contain),
        ),
      ),
    );
  }

  void _showImagePreview(List<String> images, int initialIndex) {
    appDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => GestureDetector(
        onTap: () => Navigator.pop(context),
        onLongPress: () => ImageSaver.showSaveFromFileSheet(
          images[initialIndex],
          context: context,
          extraAction: (
            icon: Icons.edit_outlined,
            label: '重命名'.tr,
            onTap: () => ImageRenameDialog.show(context, images[initialIndex]),
          ),
        ),
        child: ColoredBox(
          color: Colors.black.withValues(alpha: 0.9),
          child: Stack(children: [
            Center(
              child: InteractiveViewer(
                panEnabled: true,
                boundaryMargin: const EdgeInsets.all(20),
                minScale: 0.5,
                maxScale: 4,
                child: FadeInLocalImage(path: images[initialIndex], fit: BoxFit.contain),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
                child: Row(children: [
                  Expanded(child: Text('图片'.tr,
                      style: const TextStyle(color: Colors.white, fontSize: 15,
                          decoration: TextDecoration.none))),
                  IconButton(tooltip: '关闭'.tr,
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: Colors.white)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  void _navigateToEdit(BuildContext context) {
    final currentNote = context.read<AppProvider>().notes.firstWhere(
      (n) => n.id == widget.note.id,
      orElse: () => widget.note,
    );
    final provider = context.read<AppProvider>();
    Navigator.pushNamed(context, '/note-form', arguments: currentNote).then((_) async {
      provider.setEditRefresh(currentNote.id);
      await provider.loadNotes();
    });
  }

  void _showDeleteDialog(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    appDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('删除笔记'.tr),
        content: Text('删除后将移至回收站，确定要删除吗？'.tr),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('取消'.tr),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.read<AppProvider>().removeNote(widget.note.id);
              Navigator.pop(context);
            },
            child: Text('删除'.tr, style: TextStyle(color: errorColor)),
          ),
        ],
      ),
    );
  }

  void _shareNote() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => NoteSharePage(note: widget.note)),
    );
  }
}

/// 分散对齐段落：在正文末尾添加一个占满行宽、零高度的占位符，
/// 让可见的末行不再被文本引擎视为段落最后一行，从而也参与 justify。
class _DistributedParagraphBuilder extends MarkdownElementBuilder {
  _DistributedParagraphBuilder(this.colors);

  final ColorScheme colors;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    // 图片仍交给 Markdown 默认构建器，避免改变图片展示与点击行为。
    if (_containsImage(element)) return null;

    return LayoutBuilder(
      builder: (_, constraints) => RichText(
        textAlign: TextAlign.justify,
        text: TextSpan(
          style: preferredStyle,
          children: [
            for (final child in element.children ?? const <md.Node>[])
              _buildSpan(child),
            WidgetSpan(
              child: SizedBox(width: constraints.maxWidth, height: 0.1),
            ),
          ],
        ),
      ),
    );
  }

  bool _containsImage(md.Node node) {
    if (node is! md.Element) return false;
    if (node.tag == 'img') return true;
    return node.children?.any(_containsImage) ?? false;
  }

  InlineSpan _buildSpan(md.Node node) {
    if (node is md.Text) return TextSpan(text: node.text);
    if (node is! md.Element) return TextSpan(text: node.textContent);

    if (node.tag == 'br') return const TextSpan(text: '\n');

    final style = switch (node.tag) {
      'strong' || 'b' => const TextStyle(fontWeight: FontWeight.w600),
      'em' || 'i' => const TextStyle(fontStyle: FontStyle.italic),
      'del' || 's' => TextStyle(
          decoration: TextDecoration.lineThrough,
          color: colors.onSurface.withValues(alpha: 0.4),
        ),
      'code' => TextStyle(
          fontSize: 14,
          fontFamily: 'monospace',
          color: colors.onSurface,
          backgroundColor: colors.surfaceContainerHighest,
        ),
      'a' => TextStyle(
          color: colors.primary,
          decoration: TextDecoration.underline,
        ),
      _ => null,
    };

    return TextSpan(
      style: style,
      children: [
        for (final child in node.children ?? const <md.Node>[])
          _buildSpan(child),
      ],
    );
  }
}

// markdown puts loose-list task inputs inside the first paragraph, whereas
// flutter_markdown_plus only recognizes inputs directly inside the list item.
md.Node _normalizeTaskCheckboxes(md.Node node) {
  if (node is! md.Element) return node;
  final children = node.children;
  if (children == null || children.isEmpty) return node;
  if (node.tag == 'li') {
    final first = children.first;
    if (first is md.Element && first.tag == 'p' && first.children!.isNotEmpty) {
      final input = first.children!.first;
      if (input is md.Element && input.attributes['type'] == 'checkbox') {
        first.children!.removeAt(0);
        children.insert(0, input);
      }
    }
  }
  for (final child in children) {
    _normalizeTaskCheckboxes(child);
  }
  return node;
}

class _NoteUnorderedTaskSyntax extends md.UnorderedListWithCheckboxSyntax {
  const _NoteUnorderedTaskSyntax();
  @override
  md.Node parse(md.BlockParser parser) => _normalizeTaskCheckboxes(super.parse(parser));
}

class _NoteOrderedTaskSyntax extends md.OrderedListWithCheckboxSyntax {
  const _NoteOrderedTaskSyntax();
  @override
  md.Node parse(md.BlockParser parser) => _normalizeTaskCheckboxes(super.parse(parser));
}
