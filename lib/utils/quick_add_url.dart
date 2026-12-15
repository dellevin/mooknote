final _webUrlPattern = RegExp(
  r'''https?://[^\s<>"“”‘’，。！？；：、（）【】《》「」『』]+''',
  caseSensitive: false,
);
final _trailingUrlPunctuation = RegExp(r'''[.,!?;:)\]\}>'"]+$''');

/// 从分享文本中提取第一个有效的 HTTP(S) 链接。
///
/// 没有链接时返回原文本，避免改写用户输入的普通文字。
String cleanQuickAddInput(String input) {
  for (final match in _webUrlPattern.allMatches(input)) {
    final candidate = match.group(0)!.replaceFirst(_trailingUrlPunctuation, '');
    final uri = Uri.tryParse(candidate);
    if (uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty) {
      return candidate;
    }
  }
  return input;
}
