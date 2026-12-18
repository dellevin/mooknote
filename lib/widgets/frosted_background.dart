import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// 毛玻璃主题背景层：封面图 + 模糊 + 深色遮罩
/// 用 ImageFiltered 模糊静态图片（开销低于 BackdropFilter 实时模糊）
class FrostedBackground extends StatelessWidget {
  final String? coverPath;

  const FrostedBackground({super.key, this.coverPath});

  /// 预加载和实际绘制使用同一缓存键，首屏直接命中已解码图片。
  static ImageProvider imageProvider(BuildContext context, String path) {
    final mq = MediaQuery.of(context);
    final decodeWidth =
        (mq.size.width * mq.devicePixelRatio).clamp(1, 1080).toInt();
    final uri = Uri.tryParse(path);
    final ImageProvider image =
        uri != null && (uri.scheme == 'http' || uri.scheme == 'https')
            ? NetworkImage(path)
            : FileImage(File(path));
    return ResizeImage(image, width: decodeWidth);
  }

  @override
  Widget build(BuildContext context) {
    if (coverPath == null || coverPath!.isEmpty) {
      // 无封面兜底：纯色玻璃底
      return const ColoredBox(color: Color(0xFF121418));
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xFF121418)),
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 25, sigmaY: 25),
          child: Image(
            image: imageProvider(context, coverPath!),
            frameBuilder: (context, child, frame, synchronouslyLoaded) =>
                AnimatedOpacity(
              opacity: frame != null ? 1 : 0,
              duration: synchronouslyLoaded ||
                      !WidgetsBinding.instance.firstFrameRasterized
                  ? Duration.zero
                  : const Duration(milliseconds: 250),
              child: child,
            ),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) =>
                const ColoredBox(color: Color(0xFF121418)),
          ),
        ),
        // 深色遮罩，保证内容可读
        const ColoredBox(color: Color(0x73000000)), // 黑 ~45%
      ],
    );
  }
}
