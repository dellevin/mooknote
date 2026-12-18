import '../l10n/app_strings.dart';

/// 可直接粘贴发送的分享文案；无标题时省略名称和括号。
String formatShareLinkText({
  required String mediaType,
  required String title,
  required String url,
}) {
  final description = switch (mediaType) {
    'movie' => '点击链接打开我分享的影视'.tr,
    'book' => '点击链接打开我分享的书籍'.tr,
    'game' => '点击链接打开我分享的游戏'.tr,
    _ => '点击链接打开我分享的笔记'.tr,
  };
  final name = title.trim();
  return [description + (name.isEmpty ? '' : '【$name】'), url].join('\n');
}
