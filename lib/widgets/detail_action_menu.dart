import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';

/// 详情页悬浮操作：默认收起，向上展开编辑、删除及可选的分享、添加到片单。
class DetailActionMenu extends StatefulWidget {
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onShare;
  final VoidCallback? onGlobalSearch;
  final VoidCallback? onAddToPlaylist;
  final VoidCallback? onOnlineComplete;
  final String? onlineCompleteLabel;
  final bool compact;

  const DetailActionMenu({
    super.key,
    required this.onEdit,
    required this.onDelete,
    this.onShare,
    this.onGlobalSearch,
    this.onAddToPlaylist,
    this.onOnlineComplete,
    this.onlineCompleteLabel,
    this.compact = false,
  });

  @override
  State<DetailActionMenu> createState() => _DetailActionMenuState();
}

class _DetailActionMenuState extends State<DetailActionMenu>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    reverseDuration: const Duration(milliseconds: 200),
  );
  late final Animation<double> _expand = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  bool _open = false;

  void _setOpen(bool value) {
    if (_open == value) return;
    setState(() => _open = value);
    value ? _controller.forward() : _controller.reverse();
  }

  void _run(VoidCallback action) {
    _setOpen(false);
    action();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget action(String label, IconData icon, VoidCallback callback,
        {required Color backgroundColor, required Color foregroundColor}) {
      return Padding(
        padding: EdgeInsets.only(bottom: widget.compact ? 8 : 10),
        child: FilledButton.icon(
          onPressed: () => _run(callback),
          style: FilledButton.styleFrom(
            backgroundColor: backgroundColor,
            foregroundColor: foregroundColor,
            elevation: 2,
            minimumSize:
                Size(widget.compact ? 84 : 96, widget.compact ? 40 : 48),
            padding: EdgeInsets.symmetric(horizontal: widget.compact ? 13 : 16),
            textStyle: widget.compact ? const TextStyle(fontSize: 13) : null,
            tapTargetSize:
                widget.compact ? MaterialTapTargetSize.shrinkWrap : null,
            shape: const StadiumBorder(),
          ),
          icon: Icon(icon, size: widget.compact ? 17 : 19),
          label: Text(label),
        ),
      );
    }

    return TapRegion(
      onTapOutside: (_) => _setOpen(false),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SizeTransition(
            sizeFactor: _expand,
            axisAlignment: 1,
            child: FadeTransition(
              opacity: _expand,
              child: SlideTransition(
                position: Tween<Offset>(begin: const Offset(0, 0.25), end: Offset.zero).animate(_expand),
                child: IgnorePointer(
                  ignoring: !_open,
                  child: ExcludeSemantics(
                    excluding: !_open,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        action('编辑'.tr, Icons.edit_outlined, widget.onEdit,
                            backgroundColor: colors.primary, foregroundColor: colors.onPrimary),
                        action('删除'.tr, Icons.delete_outline, widget.onDelete,
                            backgroundColor: colors.error, foregroundColor: colors.onError),
                        if (widget.onShare != null)
                          action('分享'.tr, Icons.share_outlined, widget.onShare!,
                            backgroundColor: const Color(0xFF4CAF50), foregroundColor: Colors.white),
                        if (widget.onOnlineComplete != null)
                          action((widget.onlineCompleteLabel ?? '补全').tr, Icons.auto_fix_high_rounded,
                            widget.onOnlineComplete!,
                            backgroundColor: colors.secondary, foregroundColor: colors.onSecondary),
                        if (widget.onGlobalSearch != null)
                          action('影视搜索'.tr, Icons.travel_explore, widget.onGlobalSearch!,
                            backgroundColor: colors.tertiary, foregroundColor: colors.onTertiary),
                        if (widget.onAddToPlaylist != null)
                          action('添加到片单'.tr, Icons.playlist_add_rounded, widget.onAddToPlaylist!,
                            backgroundColor: colors.primary, foregroundColor: colors.onPrimary),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Tooltip(
            message: (_open ? '收起操作' : '更多操作').tr,
            child: Semantics(
              expanded: _open,
              child: SizedBox(
                width: widget.compact ? 42 : 48,
                height: widget.compact ? 42 : 48,
                child: FilledButton(
                  onPressed: () => _setOpen(!_open),
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    shape: const CircleBorder(),
                    elevation: 3,
                  ),
                  child: AnimatedRotation(
                    turns: _open ? 0.125 : 0,
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                    child: Icon(_open ? Icons.add : Icons.more_horiz,
                        size: widget.compact ? 22 : 24),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
