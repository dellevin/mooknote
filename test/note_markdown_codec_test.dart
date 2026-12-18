import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/utils/note_markdown_codec.dart';

void main() {
  for (final source in [
    '''普通文字''',
    '''普通正文
第二行''',
    '''# 标题''',
    '''**粗体**''',
    '''- 第一项
- 第二项''',
    '''1. 第一项
2. 第二项''',
    '''- [ ] 任务''',
    '''> 引用

后文''',
    '''```dart
print(1);
```'''
  ]) {
    test('common Markdown remains rich editable: $source', () {
      expect(
          NoteMarkdownCodec.canEditRichText(
              source, NoteMarkdownCodec.decode(source)),
          isTrue);
    });
  }
  test('headings, formatting, lists, tasks, links and code survive editing',
      () {
    const source =
        '# 标题\n\n**粗体** *斜体* ~~删除线~~ `代码`\n\n- 列表\n\n1. 有序\n\n- [ ] 待办\n- [x] 完成\n\n> 引用\n\n[链接](https://example.com)\n\n```dart\nprint(1);\n```\n\n---';
    final document = NoteMarkdownCodec.decode(source);
    final result = NoteMarkdownCodec.encode(document);
    for (final text in [
      '# 标题',
      '**粗体**',
      '_斜体_',
      '~~删除线~~',
      '`代码`',
      '- 列表',
      '1. 有序',
      '- [ ] 待办',
      '- [x] 完成',
      '> 引用',
      '[链接](https://example.com)',
      '```dart',
      'print(1);',
      '- - -'
    ]) {
      expect(result, contains(text));
    }
  });

  test('tables retain their Markdown source rather than flattening to text',
      () {
    const source = '| 名称 | 数量 |\n| --- | --- |\n| 苹果 | 2 |';
    final result = NoteMarkdownCodec.encode(NoteMarkdownCodec.decode(source));
    expect(result, contains(source));
  });

  test('image descriptions, titles and local paths survive conversion', () {
    const source = '![图片说明](/local/images/photo.png "图片标题")';
    final result = NoteMarkdownCodec.encode(NoteMarkdownCodec.decode(source));
    expect(result, contains(source));
  });

  test('newlines and higher heading levels survive conversion', () {
    const source = '第一行\n第二行\n\n#### 四级标题';
    final result = NoteMarkdownCodec.encode(NoteMarkdownCodec.decode(source));
    expect(result, contains('第一行'));
    expect(result, contains('第二行'));
    expect(result, contains('#### 四级标题'));
  });

  test('empty document can be opened and saved', () {
    expect(NoteMarkdownCodec.decode('').toPlainText(), '\n');
    expect(NoteMarkdownCodec.encode(NoteMarkdownCodec.decode('')).trim(), '');
  });
}
