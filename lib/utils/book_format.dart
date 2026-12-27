import '../l10n/app_strings.dart';

/// 字数文本：≥ 1 万转「万字」保留 1 位小数。
/// 例：195784 → 「19.6 万字」；1957 → 「1957 字」；0 → ''
String formatWordCountText(int wordCount) {
  if (wordCount <= 0) return '';
  if (wordCount >= 10000) {
    return '{n} 万字'.trf({'n': (wordCount / 10000).toStringAsFixed(1)});
  }
  return '{n} 字'.trf({'n': wordCount});
}

/// 篇幅信息：页数优先，其次字数（两者互不换算）；都为 0 返回 null。
/// label 为中文原文，供调用方按需 tr（自定义详情页会自行翻译）
({String label, String value})? bookExtentInfo({
  required int pageCount,
  required int wordCount,
}) {
  if (pageCount > 0) return (label: '页数', value: '$pageCount');
  if (wordCount > 0) return (label: '字数', value: formatWordCountText(wordCount));
  return null;
}
