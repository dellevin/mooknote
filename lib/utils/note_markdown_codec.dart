import 'dart:convert';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:markdown_quill/markdown_quill.dart';

/// 编辑时使用 Delta，持久化仍使用 Markdown，兼容详情、分享与同步。
abstract final class NoteMarkdownCodec {
  static bool canEditRichText(String source, Document document) {
    String rendered(String text) => md
        .markdownToHtml(text, extensionSet: md.ExtensionSet.gitHubFlavored)
        .replaceAllMapped(
            RegExp(r'<p>([\s\S]*?)</p>'),
            (match) =>
                '<p>${match[1]!.replaceAll(String.fromCharCode(10), ' ')}</p>')
        .replaceAllMapped(RegExp(r'<li>\s*<p>([\s\S]*?)</p>\s*'),
            (match) => '<li>${match[1]}')
        .replaceAll(RegExp(r'>\s+<'), '><')
        .trim();
    return rendered(source) == rendered(encode(document));
  }

  static Document decode(String markdown) {
    if (markdown.isEmpty) return Document();
    final delta = MarkdownToDelta(
      markdownDocument: _NoteMarkdownDocument(),
      softLineBreak: false,
      customElementToBlockAttribute: {
        for (final level in [4, 5, 6])
          'h$level': (_) => [HeaderAttribute(level: level)],
      },
      customElementToEmbeddable: {
        EmbeddableTable.tableType: EmbeddableTable.fromMdSyntax,
        'note-img': (attributes) =>
            BlockEmbed('note-image', jsonEncode(attributes)),
      },
    ).convert(markdown);
    return delta.isEmpty ? Document() : Document.fromDelta(delta);
  }

  // Keep block boundaries explicit (especially a quote followed by a paragraph).
  static String encode(Document document) => DeltaToMarkdown(
        visitLineHandleNewLine: (style, out) {
          out.write(style.containsKey(Attribute.codeBlock.key) ? '\n' : '\n\n');
        },
        customEmbedHandlers: {
          EmbeddableTable.tableType: EmbeddableTable.toMdSyntax,
          'note-image': (embed, out) {
            final attributes = jsonDecode(embed.value.data as String) as Map;
            final alt = attributes['alt'] ?? '';
            final src = attributes['src'] ?? '';
            final title = attributes['title'];
            out.write('![$alt]($src${title == null ? '' : ' "$title"'})');
          },
        },
      ).convert(document.toDelta());
}

// Built-in img handlers override custom handlers; use a distinct parsed tag.
class _NoteMarkdownDocument extends md.Document {
  _NoteMarkdownDocument()
      : super(
            encodeHtml: false,
            extensionSet: md.ExtensionSet.gitHubFlavored,
            blockSyntaxes: [const EmbeddableTableSyntax()]);

  @override
  List<md.Node> parseLines(List<String> lines) {
    final nodes = super.parseLines(lines);
    void preserveImages(List<md.Node> children) {
      for (var i = 0; i < children.length; i++) {
        final node = children[i];
        if (node is! md.Element) continue;
        if (node.tag == 'img') {
          children[i] = md.Element.empty('note-img')
            ..attributes.addAll(node.attributes);
        } else if (node.children != null) {
          preserveImages(node.children!);
        }
      }
    }

    preserveImages(nodes);
    return nodes;
  }
}
