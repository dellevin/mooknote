import 'dart:io';
import 'package:flutter/material.dart';

/// 带淡入动画的图片组件（支持本地文件 + HTTP URL）
class FadeInLocalImage extends StatefulWidget {
  final String? path;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? placeholder;
  final Widget? errorWidget;
  final Duration duration;
  final VoidCallback? onImageLoaded;
  final VoidCallback? onImageError;

  /// 截图等场景可暂时关闭淡入，确保画面以完全不透明状态绘制。
  final bool fadeIn;

  const FadeInLocalImage({
    super.key,
    required this.path,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorWidget,
    this.duration = const Duration(milliseconds: 400),
    this.onImageLoaded,
    this.onImageError,
    this.fadeIn = true,
  });

  @override
  State<FadeInLocalImage> createState() => _FadeInLocalImageState();
}

class _FadeInLocalImageState extends State<FadeInLocalImage>
    with SingleTickerProviderStateMixin {
  /// 本次会话已成功显示过的路径：再次显示时直接出图，
  /// 不再重复走 异步检查+淡入（否则 Hero 转场时详情页海报会"迟到"）
  static final Set<String> _shownPaths = {};

  /// 上限保护：长时间浏览大量不同图片后整体清空，避免无界增长
  static void _rememberShown(String path) {
    if (_shownPaths.length > 1000) _shownPaths.clear();
    _shownPaths.add(path);
  }

  late AnimationController _controller;
  late Animation<double> _opacity;
  bool _loaded = false;
  bool _error = false;
  bool _loadEventNotified = false;
  String? _imageUrl;
  bool _useNetwork = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _opacity = CurvedAnimation(parent: _controller, curve: Curves.easeIn);
    final p = widget.path;
    if (p != null && _shownPaths.contains(p)) {
      _loaded = true;
      if (p.startsWith('http')) {
        _useNetwork = true;
        _imageUrl = p;
      }
      _controller.value = 1.0;
      return;
    }
    _loadImage();
  }

  Future<void> _loadImage() async {
    if (widget.path == null || widget.path!.isEmpty) {
      setState(() => _error = true);
      return;
    }
    if (widget.path!.startsWith('http')) {
      _useNetwork = true;
      _imageUrl = widget.path;
      _rememberShown(widget.path!);
      setState(() => _loaded = true);
      _controller.forward();
      return;
    }

    final file = File(widget.path!);
    final exists = await file.exists();
    if (!mounted) return;
    if (exists) {
      _rememberShown(widget.path!);
      setState(() => _loaded = true);
      _controller.forward();
      return;
    }

    if (mounted) {
      setState(() => _error = true);
      _notifyImageError(widget.path);
    }
  }

  void _notifyImageLoaded(String? path) {
    if (_loadEventNotified || widget.onImageLoaded == null) return;
    _loadEventNotified = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.path == path) widget.onImageLoaded!();
    });
  }

  void _notifyImageError(String? path) {
    if (_loadEventNotified || widget.onImageError == null) return;
    _loadEventNotified = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.path == path) widget.onImageError!();
    });
  }

  @override
  void didUpdateWidget(FadeInLocalImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.path != oldWidget.path) {
      _error = false;
      _loaded = false;
      _useNetwork = false;
      _imageUrl = null;
      _loadEventNotified = false;
      _controller.reset();
      _loadImage();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (_error) {
      return widget.errorWidget ??
          Container(
            width: widget.width,
            height: widget.height,
            color: colors.surfaceContainerHighest,
            child: Icon(Icons.broken_image_outlined,
                size: 24, color: colors.onSurface.withValues(alpha: 0.25)),
          );
    }
    if (!_loaded) {
      return widget.placeholder ??
          Container(
            width: widget.width,
            height: widget.height,
            color: colors.surfaceContainerHighest,
          );
    }
    return FadeTransition(
      opacity:
          widget.fadeIn ? _opacity : const AlwaysStoppedAnimation<double>(1.0),
      // 按显示尺寸 × dpr 限制解码尺寸：原图（如 4000×6000）全尺寸解码可达 ~96MB，
      // 列表快速滚动时有 OOM 风险。未显式给宽高时取父级约束。
      child: LayoutBuilder(
        builder: (context, constraints) {
          final dpr = MediaQuery.devicePixelRatioOf(context);
          final w = widget.width ??
              (constraints.hasBoundedWidth ? constraints.maxWidth : null);
          final h = widget.height ??
              (constraints.hasBoundedHeight ? constraints.maxHeight : null);
          var cacheW =
              (w != null && w.isFinite && w > 0) ? (w * dpr).round() : null;
          var cacheH =
              (h != null && h.isFinite && h > 0) ? (h * dpr).round() : null;
          // cacheWidth/cacheHeight 同时给定时，ResizeImage 默认 exact 策略会把图
          // 强解成目标尺寸（破坏宽高比：竖/横图被拉成正方形），BoxFit 的裁剪随之失效。
          // 只保留长边约束、按原比例解码，缩放/裁剪交给绘制阶段的 BoxFit。
          if (cacheW != null && cacheH != null) {
            if (cacheW >= cacheH) {
              cacheH = null;
            } else {
              cacheW = null;
            }
          }
          return _useNetwork
              ? Image.network(
                  _imageUrl!,
                  width: widget.width,
                  height: widget.height,
                  fit: widget.fit,
                  cacheWidth: cacheW,
                  cacheHeight: cacheH,
                  frameBuilder:
                      (context, child, frame, wasSynchronouslyLoaded) {
                    if (frame != null) _notifyImageLoaded(widget.path);
                    return child;
                  },
                  errorBuilder: (_, e, __) {
                    _notifyImageError(widget.path);
                    debugPrint('[Image] 网络加载失败: $_imageUrl, 错误: $e');
                    return widget.errorWidget ??
                        Container(
                          width: widget.width,
                          height: widget.height,
                          color: colors.surfaceContainerHighest,
                          child: Icon(Icons.broken_image_outlined,
                              size: 24,
                              color: colors.onSurface.withValues(alpha: 0.25)),
                        );
                  },
                )
              : Image.file(
                  File(widget.path!),
                  width: widget.width,
                  height: widget.height,
                  fit: widget.fit,
                  cacheWidth: cacheW,
                  cacheHeight: cacheH,
                  frameBuilder:
                      (context, child, frame, wasSynchronouslyLoaded) {
                    if (frame != null) _notifyImageLoaded(widget.path);
                    return child;
                  },
                  errorBuilder: (_, __, ___) {
                    _notifyImageError(widget.path);
                    return widget.errorWidget ??
                        Container(
                          width: widget.width,
                          height: widget.height,
                          color: colors.surfaceContainerHighest,
                          child: Icon(Icons.broken_image_outlined,
                              size: 24,
                              color: colors.onSurface.withValues(alpha: 0.25)),
                        );
                  },
                );
        },
      ),
    );
  }
}
