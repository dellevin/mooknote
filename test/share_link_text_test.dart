import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/l10n/app_strings.dart';
import 'package:mooknote/utils/share_link_text.dart';

void main() {
  setUp(() => AppStrings.isEnglish = false);
  tearDown(() => AppStrings.isEnglish = false);
  const url = 'https://example.com/s/test';
  for (final type
      in {'movie': '影视', 'book': '书籍', 'game': '游戏', 'note': '笔记'}.entries) {
    test('${type.key} copy contains description, trimmed title and URL', () {
      expect(
          formatShareLinkText(mediaType: type.key, title: '  名称  ', url: url),
          ['点击链接打开我分享的${type.value}【名称】', url].join(String.fromCharCode(10)));
    });
  }
  for (final title in ['', '   ']) {
    test('untitled note omits placeholder and brackets: "$title"', () {
      expect(formatShareLinkText(mediaType: 'note', title: title, url: url),
          ['点击链接打开我分享的笔记', url].join(String.fromCharCode(10)));
    });
  }
  test('copy description follows the selected language', () {
    AppStrings.isEnglish = true;
    expect(
        formatShareLinkText(mediaType: 'book', title: 'Book', url: url),
        ['Open the link to view the book I shared【Book】', url]
            .join(String.fromCharCode(10)));
  });
}
