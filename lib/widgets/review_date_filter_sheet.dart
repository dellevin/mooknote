import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../utils/toast_util.dart';
import 'app_overlay.dart';
import 'edit_sheets.dart';

class ReviewDateFilterResult {
  final DateTimeRange? range;

  const ReviewDateFilterResult(this.range);
}

Future<ReviewDateFilterResult?> showReviewDateFilterSheet({
  required BuildContext context,
  DateTimeRange? initialRange,
}) async {
  var start = initialRange?.start;
  var end = initialRange?.end;
  final colors = Theme.of(context).colorScheme;
  final result = await appModalBottomSheet<Map<String, DateTime>>(
    context: context,
    backgroundColor: colors.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheetState) {
        Widget dateRow(String label, DateTime? date, VoidCallback onTap,
            VoidCallback onClear) {
          return ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            title: Text(label,
                style: TextStyle(
                    fontSize: 14,
                    color: colors.onSurface.withValues(alpha: 0.6))),
            subtitle: Text(
              date == null ? '点击选择'.tr : _formatDate(date),
              style: TextStyle(
                fontSize: 15,
                color: date == null
                    ? colors.onSurface.withValues(alpha: 0.3)
                    : colors.onSurface,
              ),
            ),
            trailing: date == null
                ? Icon(Icons.chevron_right,
                    color: colors.onSurface.withValues(alpha: 0.3))
                : IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    color: colors.onSurface.withValues(alpha: 0.4),
                    tooltip: '清除'.tr,
                    onPressed: onClear,
                  ),
            onTap: onTap,
          );
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(top: 12, bottom: 4),
                  decoration: BoxDecoration(
                    color: colors.onSurface.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('筛选日期'.tr,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface)),
                    ),
                    TextButton(
                      onPressed: () {
                        if (start == null || end == null) {
                          ToastUtil.show(sheetContext, '请选择开始和结束日期'.tr);
                          return;
                        }
                        Navigator.pop(
                            sheetContext, {'start': start!, 'end': end!});
                      },
                      child: Text('确定'.tr,
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: colors.primary)),
                    ),
                  ],
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    dateRow('开始日期'.tr, start, () async {
                      final picked = await showDatePickerSheet(
                        context: sheetContext,
                        title: '开始日期'.tr,
                        initial: start,
                        firstDate: DateTime(1900),
                        lastDate: end ?? DateTime(2100, 12, 31),
                      );
                      if (picked != null) setSheetState(() => start = picked);
                    }, () => setSheetState(() => start = null)),
                    Divider(
                      height: 0.5,
                      thickness: 0.5,
                      indent: 20,
                      color: colors.outlineVariant.withValues(alpha: 0.3),
                    ),
                    dateRow('结束日期'.tr, end, () async {
                      final picked = await showDatePickerSheet(
                        context: sheetContext,
                        title: '结束日期'.tr,
                        initial: end,
                        firstDate: start ?? DateTime(1900),
                        lastDate: DateTime(2100, 12, 31),
                      );
                      if (picked != null) setSheetState(() => end = picked);
                    }, () => setSheetState(() => end = null)),
                  ],
                ),
              ),
              if (start != null || end != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: TextButton.icon(
                      icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                      label: Text('清除筛选'.tr),
                      onPressed: () =>
                          Navigator.pop(sheetContext, <String, DateTime>{}),
                    ),
                  ),
                )
              else
                const SizedBox(height: 12),
            ],
          ),
        );
      },
    ),
  );
  if (result == null) return null;
  if (result.isEmpty) return const ReviewDateFilterResult(null);
  return ReviewDateFilterResult(
    DateTimeRange(start: result['start']!, end: result['end']!),
  );
}

String _formatDate(DateTime date) {
  return '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
}
