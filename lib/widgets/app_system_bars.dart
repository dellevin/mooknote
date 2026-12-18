import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 系统栏跟随实际主题；边到边模式下由 Flutter 绘制导航栏底色。
class AppSystemBars extends StatelessWidget {
  final Widget child;

  const AppSystemBars({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final navigationBarColor = theme.colorScheme.surface.withValues(alpha: 1);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: navigationBarColor,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness:
            isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          child,
          if (bottomInset > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: bottomInset,
              child: IgnorePointer(
                child: ColoredBox(color: navigationBarColor),
              ),
            ),
        ],
      ),
    );
  }
}
