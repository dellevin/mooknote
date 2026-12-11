import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/utils/markdown_utils.dart';
import 'package:mooknote/widgets/markdown_link.dart';

void main() {
  group('markdownToPlainText', () {
    test('keeps link labels and removes markdown syntax', () {
      expect(
        markdownToPlainText(
          '推荐阅读[导演访谈](https://example.com/interview)，还有 **幕后故事**。',
        ),
        '推荐阅读导演访谈，还有 幕后故事。',
      );
    });

    test('cleans common block syntax for list previews', () {
      expect(
        markdownToPlainText('# 标题\n\n- [ ] 待看\n> 引用\n`代码`'),
        '标题\n待看\n引用\n代码',
      );
    });

    test('preserves blank lines when requested for expanded summaries', () {
      final blank = String.fromCharCode(0x00A0);

      expect(
        markdownToPlainText(
          '**第一段**\n\n\n[第二段](https://example.com)',
          preserveBlankLines: true,
        ),
        '第一段\n$blank\n$blank\n第二段',
      );
    });
  });

  group('preserveMarkdownBlankLines', () {
    test('keeps every empty line as a visible markdown line', () {
      final blank = String.fromCharCode(0x00A0);

      expect(
        preserveMarkdownBlankLines('第一段\n\n\n第二段'),
        '第一段\n$blank\n$blank\n第二段',
      );
    });

    test('supports Windows line endings and whitespace-only lines', () {
      final blank = String.fromCharCode(0x00A0);

      expect(
        preserveMarkdownBlankLines('第一段\r\n  \r\n第二段'),
        '第一段\n$blank\n第二段',
      );
    });
  });

  group('insertMarkdownLink', () {
    test('replaces selected text and adds https by default', () {
      const value = TextEditingValue(
        text: '查看导演访谈',
        selection: TextSelection(baseOffset: 2, extentOffset: 6),
      );

      final result = insertMarkdownLink(
        value,
        label: '',
        url: 'example.com/interview',
      );

      expect(result.text, '查看[导演访谈](https://example.com/interview)');
      expect(result.selection.baseOffset, result.text.length);
    });

    test('inserts a named link at the cursor', () {
      const value = TextEditingValue(
        text: '相关：',
        selection: TextSelection.collapsed(offset: 3),
      );

      final result = insertMarkdownLink(
        value,
        label: '官方网站',
        url: 'https://example.com',
      );

      expect(result.text, '相关：[官方网站](https://example.com)');
    });
  });
}
