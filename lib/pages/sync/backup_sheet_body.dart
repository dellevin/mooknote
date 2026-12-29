import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// 以内容尺寸驱动弹窗高度，超过可用高度时才滚动。
class BackupSheetExtent extends Notification {
  BackupSheetExtent(this.panel, this.height);
  final String panel;
  final double height;
}

class BackupSheetBody extends StatelessWidget {
  const BackupSheetBody({
    super.key,
    required this.panel,
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(16, 4, 16, 16),
    this.headerHeight = kToolbarHeight,
  });

  final String panel;
  final List<Widget> children;
  final EdgeInsets padding;
  final double headerHeight;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        child: _ExtentReporter(
          onHeight: (height) {
            if (context.mounted) {
              BackupSheetExtent(panel, height + headerHeight).dispatch(context);
            }
          },
          child: Padding(
            padding: padding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      );
}

class _ExtentReporter extends SingleChildRenderObjectWidget {
  const _ExtentReporter({required this.onHeight, required super.child});
  final ValueChanged<double> onHeight;

  @override
  _RenderExtentReporter createRenderObject(BuildContext context) =>
      _RenderExtentReporter(onHeight);

  @override
  void updateRenderObject(
          BuildContext context, _RenderExtentReporter renderObject) =>
      renderObject.onHeight = onHeight;
}

class _RenderExtentReporter extends RenderProxyBox {
  _RenderExtentReporter(this.onHeight);
  ValueChanged<double> onHeight;
  double? _lastHeight;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (_lastHeight == height) return;
    _lastHeight = height;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onHeight(height);
    });
  }
}
