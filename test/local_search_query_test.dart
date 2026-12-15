import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/utils/local_search_query.dart';

void main() {
  group('parseTagSearchQuery', () {
    test('parses multiple hash-prefixed tags', () {
      expect(parseTagSearchQuery('#科幻#悬疑'), ['科幻', '悬疑']);
    });

    test('trims, normalizes, and removes duplicate tags', () {
      expect(parseTagSearchQuery('# Sci-Fi #SCI-FI# Drama '), [
        'sci-fi',
        'drama',
      ]);
    });

    test('does not treat a normal keyword as a tag query', () {
      expect(parseTagSearchQuery('科幻'), isEmpty);
    });
  });

  group('matchesAllSearchTags', () {
    test('requires every searched tag', () {
      expect(
        matchesAllSearchTags(['科幻', '悬疑', '剧情'], ['科幻', '悬疑']),
        isTrue,
      );
      expect(
        matchesAllSearchTags(['科幻', '剧情'], ['科幻', '悬疑']),
        isFalse,
      );
    });

    test('matches tags case-insensitively', () {
      expect(matchesAllSearchTags(['Sci-Fi'], ['sci-fi']), isTrue);
    });
  });
}
