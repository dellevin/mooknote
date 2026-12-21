import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// 方案级毛玻璃主题的配色：透明表面 + 白色文字，保留原方案的模块结构。
ColorScheme frostedDetailColorScheme(ColorScheme base) {
  final dark = ColorScheme.fromSeed(
    seedColor: base.primary,
    brightness: Brightness.dark,
  );
  return dark.copyWith(
    surface: Colors.transparent,
    onSurface: Colors.white,
    primary: Colors.white,
    onPrimary: const Color(0xFF17181C),
    secondary: Colors.white.withValues(alpha: 0.82),
    onSecondary: const Color(0xFF17181C),
    tertiary: Colors.white.withValues(alpha: 0.16),
    onTertiary: Colors.white,
    outline: Colors.white.withValues(alpha: 0.16),
    outlineVariant: Colors.white.withValues(alpha: 0.08),
    surfaceTint: Colors.transparent,
    surfaceContainerLowest: Colors.white.withValues(alpha: 0.035),
    surfaceContainerLow: Colors.white.withValues(alpha: 0.055),
    surfaceContainer: Colors.white.withValues(alpha: 0.075),
    surfaceContainerHigh: Colors.white.withValues(alpha: 0.095),
    surfaceContainerHighest: Colors.white.withValues(alpha: 0.13),
  );
}

/// 毛玻璃详情页及其弹层共用的文字与控件配色。
ThemeData frostedDetailThemeData(ThemeData theme) {
  final colors = frostedDetailColorScheme(theme.colorScheme);
  return theme.copyWith(
    colorScheme: colors,
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: Colors.transparent,
    cardColor: colors.surfaceContainer,
    dividerColor: colors.outlineVariant,
    iconTheme: theme.iconTheme.copyWith(color: Colors.white),
    textTheme: theme.textTheme.apply(
      bodyColor: Colors.white,
      displayColor: Colors.white,
    ),
  );
}

/// 标记当前路由属于方案级毛玻璃详情页，供通用弹层识别。
class FrostedDetailScope extends InheritedWidget {
  const FrostedDetailScope({super.key, required super.child});

  static bool isFrosted(BuildContext context) =>
      context.getInheritedWidgetOfExactType<FrostedDetailScope>() != null;

  @override
  bool updateShouldNotify(FrostedDetailScope oldWidget) => false;
}

/// 在当前详情页下面铺一层模糊海报与深色遮罩，不改变方案内容布局。
class FrostedDetailTheme extends StatelessWidget {
  final String? imagePath;
  final Widget child;

  const FrostedDetailTheme({
    super.key,
    required this.imagePath,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FrostedDetailScope(
      child: Theme(
        data: frostedDetailThemeData(theme),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF1B1D23), Color(0xFF0C0D10)],
                  ),
                ),
              ),
            ),
            if (imagePath != null && imagePath!.isNotEmpty)
              Positioned.fill(
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26),
                  child: Image.file(
                    File(imagePath!),
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.58),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 220,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.26),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}
