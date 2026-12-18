import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import 'frosted_background.dart';

/// 背景属于页面本身，转场时不透出下层页面的文字和卡片。
class FrostedPageSurface extends StatelessWidget {
  final Widget child;
  const FrostedPageSurface({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider?>();
    if (provider?.frostedActive != true) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        FrostedBackground(coverPath: provider!.frostedCoverPath),
        child,
      ],
    );
  }
}

/// 不使用整页透明度或快照，让玻璃页面从动画第一帧起就有完整背景。
class FrostedPageTransitionsBuilder extends PageTransitionsBuilder {
  const FrostedPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
      PageRoute<T> route,
      BuildContext context,
      Animation<double> animation,
      Animation<double> secondaryAnimation,
      Widget child) {
    return SlideTransition(
      position: animation.drive(
          Tween(begin: const Offset(0, 0.08), end: Offset.zero)
              .chain(CurveTween(curve: Curves.easeOutCubic))),
      child: FrostedPageSurface(child: child),
    );
  }
}
