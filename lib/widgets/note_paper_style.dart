import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import 'app_overlay.dart';

enum NotePaperStyle {
  plain('简洁白纸', '干净留白，专注内容'),
  warm('暖色信纸', '柔和暖色，记录日常'),
  ruled('横线纸', '轻盈横线，熟悉的笔记感');

  const NotePaperStyle(this.label, this.description);
  final String label;
  final String description;

  Color background(ColorScheme colors) {
    final dark = colors.brightness == Brightness.dark;
    return switch (this) {
      plain => colors.surface,
      warm => dark ? const Color(0xFF28241F) : const Color(0xFFFAF4E8),
      ruled => dark ? const Color(0xFF202625) : const Color(0xFFF5F8F5),
    };
  }
}

/// Paper decoration stays behind content and never participates in hit testing.
class NotePaperSurface extends StatelessWidget {
  const NotePaperSurface(
      {super.key,
      required this.style,
      required this.child,
      this.preview = false});
  final NotePaperStyle style;
  final Widget child;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      color: style.background(colors),
      child: CustomPaint(
        painter: _PaperPattern(
            style,
            colors.onSurface.withValues(
                alpha: colors.brightness == Brightness.dark ? 0.07 : 0.055),
            preview
                ? 12
                : 14 * 1.65 * MediaQuery.textScalerOf(context).scale(1)),
        child: child,
      ),
    );
  }
}

class _PaperPattern extends CustomPainter {
  const _PaperPattern(this.style, this.ink, this.spacing);
  final NotePaperStyle style;
  final Color ink;
  final double spacing;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = ink
      ..strokeWidth = 0.5;
    if (style == NotePaperStyle.ruled) {
      for (double y = spacing; y < size.height; y += spacing) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      }
    } else if (style == NotePaperStyle.warm) {
      for (double y = 6; y < size.height; y += 14) {
        for (double x = 5; x < size.width; x += 17) {
          canvas.drawCircle(
              Offset(x + (y.toInt().isEven ? 3 : 0), y), 0.45, paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_PaperPattern oldDelegate) =>
      style != oldDelegate.style ||
      ink != oldDelegate.ink ||
      spacing != oldDelegate.spacing;
}

Future<NotePaperStyle?> showNotePaperStyleSheet(
        BuildContext context, NotePaperStyle selected) =>
    appModalBottomSheet<NotePaperStyle>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Expanded(
                      child: Text('纸张样式'.tr,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w600))),
                  IconButton(
                      tooltip: '关闭'.tr,
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded)),
                ]),
                const SizedBox(height: 8),
                for (final style in NotePaperStyle.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Semantics(
                      selected: style == selected,
                      button: true,
                      child: Material(
                        color: style == selected
                            ? colors.surfaceContainerHighest
                            : colors.surfaceContainerLow,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                                color: style == selected
                                    ? colors.primary.withValues(alpha: 0.5)
                                    : colors.outlineVariant
                                        .withValues(alpha: 0.5))),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: ValueKey('note-paper-option-${style.name}'),
                          onTap: () => Navigator.pop(context, style),
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: NotePaperSurface(
                                    style: style,
                                    preview: true,
                                    child: SizedBox(
                                      width: 68,
                                      height: 80,
                                      child: Padding(
                                        padding: const EdgeInsets.all(10),
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                  width: 26,
                                                  height: 4,
                                                  color: colors.onSurface
                                                      .withValues(alpha: 0.5)),
                                              const SizedBox(height: 12),
                                              for (final width in [
                                                44.0,
                                                38.0,
                                                44.0,
                                                26.0
                                              ])
                                                Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            bottom: 7),
                                                    child: Container(
                                                        width: width,
                                                        height: 2,
                                                        color: colors.onSurface
                                                            .withValues(
                                                                alpha: 0.16))),
                                            ]),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      Text(style.label.tr,
                                          style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600)),
                                      const SizedBox(height: 4),
                                      Text(style.description.tr,
                                          style: TextStyle(
                                              fontSize: 12,
                                              height: 1.5,
                                              color: colors.onSurfaceVariant)),
                                    ])),
                                const SizedBox(width: 8),
                                Icon(
                                    style == selected
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked,
                                    size: 21,
                                    color: style == selected
                                        ? colors.primary
                                        : colors.outline),
                              ])),
                        ),
                      ),
                    ),
                  ),
              ]),
            ));
      },
    );
