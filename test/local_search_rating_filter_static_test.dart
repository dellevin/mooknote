import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('local search supports rating range and exact rating filters', () {
    final source =
        File('lib/pages/online_search/search_page.dart').readAsStringSync();

    expect(source, contains('bool _ratingExactMode = false;'));
    expect(source, contains('double? _ratingMin;'));
    expect(source, contains('double? _ratingMax;'));
    expect(source, contains("'movie' => (data as Movie).rating"));
    expect(source, contains("'book' => (data as Book).rating"));
    expect(source, contains("'game' => (data as Game).rating"));
    expect(source, contains('(rating - _ratingMin!).abs() < 0.0001'));
    expect(source, contains('rating >= _ratingMin! && rating <= _ratingMax!'));
    expect(source, contains('!_hasCategoryFilter &&'));
    expect(source, contains('!_hasDateFilter &&'));
    expect(source, contains('!_hasRatingFilter)'));
    expect(source, contains("modeButton('评分区间'.tr"));
    expect(source, contains("modeButton('指定评分'.tr"));
    expect(source, contains("'请输入 1–10 之间的评分'.tr"));
    expect(source, contains("'最低评分不能高于最高评分'.tr"));
    expect(
        source,
        contains(
            'Navigator.pop(sheetContext, <double>[exactMode ? 1 : 0, min, max])'));
  });
}
