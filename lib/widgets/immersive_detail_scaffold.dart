import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import 'app_back_button.dart';

/// 书籍和游戏沉浸式封面的页面骨架，与影视保持相同结构：
/// 大图头部、渐变信息层、圆角普通内容区，不使用整页毛玻璃。
class ImmersiveDetailScaffold extends StatefulWidget {
  final String title;
  final bool showHeader;
  final Widget header;
  final List<Widget> content;
  final Widget floatingActions;
  final VoidCallback onStylePressed;
  final Key? contentSurfaceKey;
  final bool overlapContent;
  final Color navigationColor;

  const ImmersiveDetailScaffold({
    super.key,
    required this.title,
    required this.showHeader,
    required this.header,
    required this.content,
    required this.floatingActions,
    required this.onStylePressed,
    this.contentSurfaceKey,
    this.overlapContent = true,
    this.navigationColor = Colors.white,
  });

  @override
  State<ImmersiveDetailScaffold> createState() =>
      _ImmersiveDetailScaffoldState();
}

class _ImmersiveDetailScaffoldState extends State<ImmersiveDetailScaffold> {
  final ScrollController _scrollController = ScrollController();
  bool _scrolled = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    final scrolled = _scrollController.offset > 10;
    if (_scrolled != scrolled) setState(() => _scrolled = scrolled);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final safeTop = MediaQuery.paddingOf(context).top;
    final solidNavigation = !widget.showHeader || _scrolled;

    return Scaffold(
      backgroundColor: colors.surface,
      body: Stack(
        fit: StackFit.expand,
        children: [
          SingleChildScrollView(
            controller: _scrollController,
            child: Column(
              children: [
                if (widget.showHeader)
                  widget.header
                else
                  SizedBox(height: safeTop + 48),
                Transform.translate(
                  offset: Offset(
                    0,
                    widget.showHeader && widget.overlapContent ? -20 : 0,
                  ),
                  child: Container(
                    key: widget.contentSurfaceKey,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: widget.showHeader && widget.overlapContent
                          ? const BorderRadius.vertical(
                              top: Radius.circular(22),
                            )
                          : null,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.showHeader && widget.overlapContent)
                          const SizedBox(height: 12),
                        ...widget.content,
                        const SizedBox(height: 120),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: EdgeInsets.only(top: safeTop),
              color: solidNavigation ? colors.surface : Colors.transparent,
              child: SizedBox(
                height: 48,
                child: Row(
                  children: [
                    const SizedBox(width: 4),
                    AppBackButton(
                      color: solidNavigation
                          ? colors.onSurface
                          : widget.navigationColor,
                      size: 15,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: AnimatedOpacity(
                        opacity: solidNavigation ? 1 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.tune,
                        size: 20,
                        color: solidNavigation
                            ? colors.onSurface
                            : widget.navigationColor,
                      ),
                      tooltip: '切换样式'.tr,
                      onPressed: widget.onStylePressed,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 24,
            child: widget.floatingActions,
          ),
        ],
      ),
    );
  }
}
