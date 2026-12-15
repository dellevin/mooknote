import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/utils/quick_add_url.dart';

void main() {
  group('cleanQuickAddInput', () {
    test('extracts only the first valid URL from shared text', () {
      const input = '分享一个页面 https://movie.douban.com/subject/1292052/ 更多内容 '
          'https://example.com/second';

      expect(
        cleanQuickAddInput(input),
        'https://movie.douban.com/subject/1292052/',
      );
    });

    test('stops at Chinese punctuation without whitespace', () {
      expect(
        cleanQuickAddInput('好书推荐：https://fanqienovel.com/page/12345，复制后打开'),
        'https://fanqienovel.com/page/12345',
      );
    });

    test('removes trailing punctuation around a shared URL', () {
      expect(
        cleanQuickAddInput('链接：(https://store.steampowered.com/app/570/).'),
        'https://store.steampowered.com/app/570/',
      );
    });

    test('skips an invalid URL and returns the first valid one', () {
      expect(
        cleanQuickAddInput(
          '无效 http:///missing-host 有效 https://example.com/path?q=1',
        ),
        'https://example.com/path?q=1',
      );
    });

    test('keeps ordinary text unchanged when it has no URL', () {
      const input = '这是一段普通文字，不是分享链接。';
      expect(cleanQuickAddInput(input), input);
    });
  });
}
