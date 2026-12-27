import '../l10n/app_strings.dart';

/// 秒级时长文本：有秒值时按秒精确展示，否则回退按分钟。
/// 例：7080 → 「1小时58分」；1420 → 「23分40秒」；0 → ''
String formatDurationText(int minutes, int seconds) {
  final total = seconds > 0 ? seconds : minutes * 60;
  if (total <= 0) return '';
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = seconds > 0 ? total % 60 : 0;
  final parts = <String>[];
  if (h > 0) parts.add('{h}小时'.trf({'h': h}));
  if (m > 0) parts.add('{m}分'.trf({'m': m}));
  if (s > 0) parts.add('{s}秒'.trf({'s': s}));
  return parts.join('');
}

/// 表格导出用：H:MM:SS / MM:SS，0 → ''
String formatDurationClock(int minutes, int seconds) {
  final total = seconds > 0 ? seconds : minutes * 60;
  if (total <= 0) return '';
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final mm = m.toString().padLeft(2, '0');
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}
