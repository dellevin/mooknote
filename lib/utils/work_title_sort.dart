import 'package:lpinyin/lpinyin.dart';

final Map<String, String> _titlePinyinCache = {};

/// 作品名称统一排序：中文按拼音，英文不区分大小写；同名按 ID 稳定排序。
void sortWorksByTitle<T>(
  List<T> works, {
  required String Function(T) titleOf,
  required String Function(T) idOf,
}) {
  String sortKey(String title) => _titlePinyinCache.putIfAbsent(title, () {
        if (_titlePinyinCache.length >= 5000) _titlePinyinCache.clear();
        return PinyinHelper.getPinyinE(title, separator: '').toLowerCase();
      });

  works.sort((a, b) {
    final result = sortKey(titleOf(a)).compareTo(sortKey(titleOf(b)));
    if (result != 0) return result;
    return idOf(a).compareTo(idOf(b));
  });
}
