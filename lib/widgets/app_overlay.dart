import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import 'frosted_detail_theme.dart';

/// 毛玻璃主题下的通用磨砂面板：真实背景模糊 + 半透明深色
/// 仅在毛玻璃模式下生效，其余主题直接透传 child，不影响原样式
class FrostedPanel extends StatelessWidget {
  final Widget child;
  final BorderRadiusGeometry borderRadius;
  final Color color;
  final bool forceFrosted;

  const FrostedPanel({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.color = const Color(0xCC121418),
    this.forceFrosted = false,
  });

  @override
  Widget build(BuildContext context) {
    final frosted = forceFrosted || context.watch<AppProvider>().frostedActive;
    if (!frosted) return child;
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: ColoredBox(color: color, child: child),
      ),
    );
  }
}

/// 毛玻璃版底部弹层：毛玻璃模式下自动加磨砂，其余主题与原 showModalBottomSheet 一致
Future<T?> appModalBottomSheet<T>({
  required BuildContext context,
  Color? backgroundColor,
  Color? barrierColor,
  double? elevation,
  ShapeBorder? shape,
  bool isScrollControlled = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useSafeArea = false,
  bool showDragHandle = false,
  BoxConstraints? constraints,
  bool useRootNavigator = false,
  bool forceFrosted = false,
  required WidgetBuilder builder,
}) {
  final frosted = forceFrosted ||
      FrostedDetailScope.isFrosted(context) ||
      context.read<AppProvider>().frostedActive;
  return showModalBottomSheet(
    context: context,
    backgroundColor: frosted ? Colors.transparent : backgroundColor,
    barrierColor: barrierColor,
    elevation: elevation,
    shape: shape,
    isScrollControlled: isScrollControlled,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    useSafeArea: useSafeArea,
    showDragHandle: showDragHandle,
    constraints: constraints,
    useRootNavigator: useRootNavigator,
    builder: (ctx) {
      final content = builder(ctx);
      if (!frosted) return content;
      return FrostedPanel(
        forceFrosted: frosted,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        child: content,
      );
    },
  );
}

/// 弹窗/弹层专用的 TextEditingController 宿主：
/// controller 随弹窗子树卸载（退出动画结束后）才 dispose。
/// 不要在路由返回 Future 的 .then 里 dispose——pop 后 Future 立即完成，
/// 但退出动画期间子树仍在，键盘收起等 MediaQuery 变化会触发重建，
/// TextField 用到已 dispose 的 controller 会直接崩溃。
class OwnedTextController extends StatefulWidget {
  final String? initialText;
  final Widget Function(BuildContext context, TextEditingController controller)
      builder;

  const OwnedTextController(
      {super.key, this.initialText, required this.builder});

  @override
  State<OwnedTextController> createState() => _OwnedTextControllerState();
}

class _OwnedTextControllerState extends State<OwnedTextController> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}

/// 毛玻璃只作用于 Dialog 的实际面板，不覆盖外围布局和遮罩。
Future<T?> appDialog<T>({
  required BuildContext context,
  bool barrierDismissible = true,
  Color? barrierColor,
  bool useSafeArea = true,
  RouteSettings? routeSettings,
  bool useRootNavigator = true,
  bool forceFrosted = false,
  required WidgetBuilder builder,
}) {
  final frosted = forceFrosted || context.read<AppProvider>().frostedActive;
  if (frosted) {
    final themes = InheritedTheme.capture(
      from: context,
      to: Navigator.of(context, rootNavigator: useRootNavigator).context,
    );
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierColor: barrierColor ?? Colors.black54,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      routeSettings: routeSettings,
      useRootNavigator: useRootNavigator,
      pageBuilder: (context, animation, secondaryAnimation) {
        Widget page = themes.wrap(Builder(
          builder: (context) => _FrostedDialogSurface(child: builder(context)),
        ));
        if (useSafeArea) page = SafeArea(child: page);
        return page;
      },
      // 整体淡入会让 BackdropFilter 在动画期间失效；面板只做轻微缩放。
      transitionDuration: const Duration(milliseconds: 200),
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          ScaleTransition(
        scale: animation.drive(Tween(begin: 0.96, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOutCubic))),
        child: child,
      ),
    );
  }
  return showDialog(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: barrierColor,
    useSafeArea: useSafeArea,
    routeSettings: routeSettings,
    useRootNavigator: useRootNavigator,
    builder: builder,
  );
}

/// 保留原始 AlertDialog/Dialog 结构和交互，仅在其 Material 边界后绘制磨砂。
/// 不能直接包 BackdropFilter：Dialog 的对齐布局本身占据整屏。
class _FrostedDialogSurface extends SingleChildRenderObjectWidget {
  const _FrostedDialogSurface({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFrostedDialog();
}

class _RenderFrostedDialog extends RenderProxyBox {
  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    RenderPhysicalShape? panel;
    void findPanel(RenderObject object) {
      if (panel != null) return;
      if (object is RenderPhysicalShape) {
        panel = object;
      } else {
        object.visitChildren(findPanel);
      }
    }

    if (child != null) findPanel(child!);
    final material = panel;
    if (material != null) {
      final path = material.clipper!
          .getClip(material.size)
          .transform(material.getTransformTo(this).storage);
      context.pushClipPath(true, offset, path.getBounds(), path,
          (context, offset) {
        context.pushLayer(
          BackdropFilterLayer(
              filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22)),
          (context, offset) => context.canvas.drawPath(
              path.shift(offset), Paint()..color = const Color(0xEB121418)),
          offset,
        );
      });
    }
    super.paint(context, offset);
  }
}
