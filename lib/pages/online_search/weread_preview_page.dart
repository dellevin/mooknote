import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../utils/status_labels.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_overlay.dart';

/// 微信读书搜索结果预览，选择阅读状态后加入书库。
class WereadPreviewPage extends StatefulWidget {
  const WereadPreviewPage({
    super.key,
    required this.detail,
    required this.coverUrl,
    required this.onAdd,
  });

  final Map<String, dynamic> detail;
  final String coverUrl;
  final Future<bool> Function(String status) onAdd;

  @override
  State<WereadPreviewPage> createState() => _WereadPreviewPageState();
}

class _WereadPreviewPageState extends State<WereadPreviewPage> {
  bool _adding = false;

  Future<void> _add(String status) async {
    if (_adding) return;
    setState(() => _adding = true);
    try {
      if (await widget.onAdd(status) && mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  void _showAddSheet() {
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet<void>(
      context: context,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: colors.onSurface.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text('添加到'.tr,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface)),
            const SizedBox(height: 14),
            for (final status in StatusLabels.orderedKeys('book'))
              InkWell(
                onTap: () {
                  Navigator.pop(ctx);
                  _add(status);
                },
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(children: [
                    Icon(_statusIcon(status),
                        size: 22,
                        color: colors.onSurface.withValues(alpha: 0.6)),
                    const SizedBox(width: 12),
                    Text(StatusLabels.label('book', status),
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: colors.onSurface)),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  IconData _statusIcon(String status) => switch (status) {
        'read' => Icons.check_circle_outline,
        'reading' => Icons.play_circle_outline,
        'want_to_read' => Icons.bookmark_outline,
        _ => Icons.cancel_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final title = widget.detail['title']?.toString() ?? '';
    final author = widget.detail['author']?.toString() ?? '';
    final summary = widget.detail['summary']?.toString() ?? '';
    final recommendation = widget.detail['recommendText']?.toString() ?? '';
    final details = <(String, String)>[
      ('译者'.tr, widget.detail['translator']?.toString() ?? ''),
      ('出版社'.tr, widget.detail['publisher']?.toString() ?? ''),
      ('出版时间'.tr, widget.detail['releaseDate']?.toString() ?? ''),
      ('ISBN', widget.detail['isbn']?.toString() ?? ''),
      ('字数'.tr, widget.detail['wordCount']?.toString() ?? ''),
      ('分类'.tr, widget.detail['genres']?.toString() ?? ''),
    ].where((item) => item.$2.trim().isNotEmpty).toList();

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(title),
      ),
      floatingActionButton: _adding
          ? null
          : FloatingActionButton(
              onPressed: _showAddSheet,
              backgroundColor: colors.primary,
              child: Icon(Icons.add, color: colors.onPrimary),
            ),
      body: Column(
        children: [
          if (_adding) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 110,
                        height: 156,
                        child: widget.coverUrl.isEmpty
                            ? _coverFallback(colors)
                            : Image.network(
                                widget.coverUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    _coverFallback(colors),
                              ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                  color: colors.onSurface)),
                          if (author.trim().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(author,
                                style: TextStyle(
                                    fontSize: 13,
                                    color: colors.onSurfaceVariant)),
                          ],
                          if (recommendation.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 5),
                              decoration: BoxDecoration(
                                color: colors.primaryContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text('${'推荐值'.tr} $recommendation',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: colors.onPrimaryContainer)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                for (final (label, value) in details)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 84,
                          child: Text(label,
                              style: TextStyle(
                                  fontSize: 12,
                                  color: colors.onSurface
                                      .withValues(alpha: 0.45))),
                        ),
                        Expanded(
                          child: Text(value,
                              style: TextStyle(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: colors.onSurface
                                      .withValues(alpha: 0.75))),
                        ),
                      ],
                    ),
                  ),
                if (summary.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('简介'.tr,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface)),
                  const SizedBox(height: 8),
                  Text(summary,
                      style: TextStyle(
                          fontSize: 13,
                          height: 1.6,
                          color: colors.onSurface.withValues(alpha: 0.7))),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _coverFallback(ColorScheme colors) => ColoredBox(
        color: colors.surfaceContainerHigh,
        child: Icon(Icons.menu_book_outlined,
            size: 48, color: colors.onSurfaceVariant),
      );
}
