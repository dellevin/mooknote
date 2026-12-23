import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('local search filters by fixed media category fields', () {
    final source =
        File('lib/pages/online_search/search_page.dart').readAsStringSync();

    expect(source, contains("('电影', 'movie')"));
    expect(source, contains("('电视剧', 'tv')"));
    expect(source, contains("('书籍', 'book')"));
    expect(source, contains("('小说', 'novel')"));
    expect(source, contains("('数字版', 'digital')"));
    expect(source, contains("('卡带', 'cartridge')"));
    expect(source, contains("'movie' => (data as Movie).category"));
    expect(source, contains("'book' => (data as Book).category"));
    expect(source, contains("'game' => (data as Game).category"));
    expect(source, contains('final Set<(String, String)> _categoryFilters'));
    expect(source, contains('_categoryFilters.contains((type, category))'));
    expect(source, contains('StatefulBuilder'));
    expect(source, contains('_matchesCategoryFilter(type, data)'));
    expect(source, contains('_showCategoryFilterSheet'));
    expect(source, contains('void applyFilter(VoidCallback update)'));
    expect(source, contains('applyFilter(_categoryFilters.clear)'));
    expect(source, contains('_categoryFilters.remove(key)'));
    expect(source, contains('_categoryFilters.add(key)'));

    final categoryIndex = source.indexOf('_filterChip(_categoryFilterLabel');
    final dateIndex = source.indexOf('_filterChip(_dateFilterLabel');
    final ratingIndex = source.indexOf('_filterChip(_ratingFilterLabel');
    final movieTypeIndex = source.indexOf("_filterChip('影视'.tr");
    expect(categoryIndex, greaterThan(-1));
    expect(categoryIndex, lessThan(movieTypeIndex));
    expect(dateIndex, lessThan(movieTypeIndex));
    expect(ratingIndex, lessThan(movieTypeIndex));
  });
}
