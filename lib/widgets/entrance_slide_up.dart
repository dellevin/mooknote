import 'dart:async';

import 'package:flutter/material.dart';

/// 列表条目入场动画：自下而上飞入并淡入，按 [index] 交错延迟。
/// [animate] 为 false 时直接呈现最终态——滚动回收重建的条目不重播动画。
/// [generation] 递增时（首屏加载完成、切换回该 Tab）强制重播一次。
class EntranceSlideUp extends StatefulWidget {
  final int index;
  final bool animate;
  final int generation;
  final Widget child;

  const EntranceSlideUp({
    super.key,
    required this.index,
    required this.animate,
    required this.child,
    this.generation = 0,
  });

  @override
  State<EntranceSlideUp> createState() => _EntranceSlideUpState();
}

class _EntranceSlideUpState extends State<EntranceSlideUp>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final Animation<double> _fade =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, 0.16),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _start(widget.animate);
  }

  @override
  void didUpdateWidget(covariant EntranceSlideUp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.generation != oldWidget.generation) {
      _start(widget.animate);
    }
  }

  void _start(bool animate) {
    _delayTimer?.cancel();
    if (!animate) {
      _controller.value = 1;
      return;
    }
    _controller.reset();
    // 首屏最多 50 条，延迟封顶避免后排条目等待过久
    final delay = Duration(milliseconds: widget.index.clamp(0, 9) * 45);
    if (delay == Duration.zero) {
      _controller.forward();
    } else {
      _delayTimer = Timer(delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}
