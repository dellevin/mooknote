import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../services/steam_service.dart';
import '../../utils/status_labels.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_overlay.dart';

/// Steam 搜索结果预览；选择状态后再将游戏加入本地库。
class SteamPreviewPage extends StatefulWidget {
  const SteamPreviewPage({
    super.key,
    required this.item,
    required this.prefill,
    required this.onAdd,
  });

  final SteamSearchItem item;
  final Map<String, dynamic> prefill;
  final Future<bool> Function(String status) onAdd;

  @override
  State<SteamPreviewPage> createState() => _SteamPreviewPageState();
}

class _SteamPreviewPageState extends State<SteamPreviewPage> {
  bool _adding = false;

  Future<void> _add(String status) async {
    if (_adding) return;
    setState(() => _adding = true);
    try {
      final added = await widget.onAdd(status);
      if (added && mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  void _showAddSheet() {
    final colors = Theme.of(context).colorScheme;
    appModalBottomSheet(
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
                        borderRadius: BorderRadius.circular(2)))),
            Text('添加到'.tr,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface)),
            const SizedBox(height: 14),
            for (final status in StatusLabels.orderedKeys('game'))
              _sheetItem(ctx, colors, _statusIcon(status),
                  StatusLabels.label('game', status), status),
          ]),
        ),
      ),
    );
  }

  IconData _statusIcon(String status) => switch (status) {
        'completed' => Icons.check_circle_outline,
        'playing' => Icons.play_circle_outline,
        'want_to_play' => Icons.bookmark_outline,
        _ => Icons.cancel_outlined,
      };

  Widget _sheetItem(BuildContext ctx, ColorScheme colors, IconData icon,
      String label, String status) {
    return InkWell(
      onTap: () {
        Navigator.pop(ctx);
        _add(status);
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        margin: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Icon(icon, size: 22, color: colors.onSurface.withValues(alpha: 0.6)),
          const SizedBox(width: 12),
          Text(label,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: colors.onSurface)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final title = widget.prefill['title']?.toString() ?? widget.item.title;
    final summary = widget.prefill['summary']?.toString() ?? '';
    final developers =
        List<String>.from(widget.prefill['developer'] ?? const []);
    final genres = List<String>.from(widget.prefill['genres'] ?? const []);
    final platforms =
        List<String>.from(widget.prefill['platforms'] ?? const []);
    final releaseDate = widget.prefill['releaseDate'] as DateTime?;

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
              child: Icon(Icons.add, color: colors.onPrimary)),
      body: Column(
        children: [
          if (_adding) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: AspectRatio(
                    aspectRatio: 460 / 215,
                    child: Image.network(
                      widget.item.imageUrl.isNotEmpty
                          ? widget.item.imageUrl
                          : widget.item.coverUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: colors.surfaceContainerHigh,
                        alignment: Alignment.center,
                        child: Icon(Icons.sports_esports_outlined,
                            size: 44, color: colors.onSurfaceVariant),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(title,
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface)),
                const SizedBox(height: 10),
                if (widget.item.reviewLabel.isNotEmpty ||
                    widget.item.reviewPercent != null)
                  _InfoLine(
                    icon: Icons.thumb_up_alt_outlined,
                    label: '评测'.tr,
                    value: [
                      widget.item.reviewLabel,
                      if (widget.item.reviewPercent != null)
                        '${widget.item.reviewPercent}%',
                    ].where((value) => value.isNotEmpty).join(' '),
                  ),
                if (widget.item.priceText.isNotEmpty)
                  _InfoLine(
                    icon: Icons.sell_outlined,
                    label: '价格'.tr,
                    value: widget.item.priceText,
                  ),
                if (releaseDate != null || widget.item.releaseText.isNotEmpty)
                  _InfoLine(
                    icon: Icons.calendar_today_outlined,
                    label: '发售日期'.tr,
                    value: releaseDate == null
                        ? widget.item.releaseText
                        : '${releaseDate.year}-${releaseDate.month.toString().padLeft(2, '0')}-${releaseDate.day.toString().padLeft(2, '0')}',
                  ),
                if (developers.isNotEmpty)
                  _InfoLine(
                      icon: Icons.business_outlined,
                      label: '开发商'.tr,
                      value: developers.join('、')),
                if (genres.isNotEmpty)
                  _InfoLine(
                      icon: Icons.category_outlined,
                      label: '游戏类型'.tr,
                      value: genres.join('、')),
                if (platforms.isNotEmpty)
                  _InfoLine(
                      icon: Icons.devices_outlined,
                      label: '游戏平台'.tr,
                      value: platforms.join('、')),
                if (summary.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('简介'.tr,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface)),
                  const SizedBox(height: 6),
                  Text(summary,
                      style: TextStyle(
                          fontSize: 13,
                          height: 1.6,
                          color: colors.onSurfaceVariant)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine(
      {required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: colors.onSurfaceVariant),
          const SizedBox(width: 8),
          Text('$label：',
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
          Expanded(
            child: Text(value,
                style: TextStyle(fontSize: 12, color: colors.onSurface)),
          ),
        ],
      ),
    );
  }
}
