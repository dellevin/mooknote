import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

const int _defaultMaxCapturePixels = 12000000;
const double _defaultMaxTextureSide = 12000;

double calculateCapturePixelRatio(
  Size logicalSize, {
  double preferredPixelRatio = 3,
  int maxPixels = _defaultMaxCapturePixels,
  double maxTextureSide = _defaultMaxTextureSide,
}) {
  if (logicalSize.isEmpty) return preferredPixelRatio;

  final pixelLimitRatio =
      math.sqrt(maxPixels / (logicalSize.width * logicalSize.height));
  final sideLimitRatio =
      maxTextureSide / math.max(logicalSize.width, logicalSize.height);
  return math.min(
      preferredPixelRatio, math.min(pixelLimitRatio, sideLimitRatio));
}

/// Captures a repaint boundary as PNG while bounding the temporary RGBA image.
/// The ui.Image is always released after encoding.
Future<Uint8List> captureBoundaryPng(
  RenderRepaintBoundary boundary, {
  double preferredPixelRatio = 3,
  int maxPixels = _defaultMaxCapturePixels,
  double maxTextureSide = _defaultMaxTextureSide,
}) async {
  final ratio = calculateCapturePixelRatio(
    boundary.size,
    preferredPixelRatio: preferredPixelRatio,
    maxPixels: maxPixels,
    maxTextureSide: maxTextureSide,
  );
  final image = await boundary.toImage(pixelRatio: ratio);
  try {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) throw StateError('Unable to encode image as PNG');
    return byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );
  } finally {
    image.dispose();
  }
}
