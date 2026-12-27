/// 网页抓取/解析的公共文本工具：UA、HTML 转义、日期归一、列表归一。
/// 各来源 parser 与 service 共用，避免同一逻辑多份实现。
library;

/// 抓取网页/图片时使用的桌面 UA（与各来源的代理设置无关）
const String webUserAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
    'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';

/// 取第一个正则捕获组，未匹配返回 null
String? firstMatchGroup(String html, RegExp re) => re.firstMatch(html)?[1];

/// 去掉 HTML 标签
String stripHtmlTags(String s) => s.replaceAll(RegExp(r'<[^>]+>'), '');

/// 还原常见 HTML 实体
String unescapeHtml(String s) => s
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&#x27;', "'");

/// 「2023年3月」「2023-3-15」→ yyyy-MM-dd；缺月/日补 01，无法识别返回 ''
String normalizeDateToIso(String s) {
  final m = RegExp(r'(\d{4})\s*[年\-/.]?\s*(\d{1,2})?\s*[月\-/.]?\s*(\d{1,2})?')
      .firstMatch(s);
  if (m == null) return '';
  return '${m[1]}-${(m[2] ?? '01').padLeft(2, '0')}-'
      '${(m[3] ?? '01').padLeft(2, '0')}';
}

/// 依次取第一个非空（trim 后）字符串，全部为空返回 ''
String firstNonEmpty(Iterable<String?> values) {
  for (final v in values) {
    final s = v?.trim() ?? '';
    if (s.isNotEmpty) return s;
  }
  return '';
}

/// 列表值归一：List 或单值 → 按 /、,， 拆分、去空白、去空项
List<String> splitListValue(Object? value) {
  if (value == null) return const [];
  final values = value is List ? value : [value];
  return values
      .expand((item) => item.toString().split(RegExp(r'[/、,，]')))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
}
