import 'package:flutter/rendering.dart';

/// Calculates a bounded image decode size from its rendered logical size.
///
/// Only the longer edge is constrained when both dimensions are known so the
/// codec preserves the source aspect ratio. Unbounded dimensions are ignored.
({int? cacheWidth, int? cacheHeight}) calculateImageDecodeSize({
  required BoxConstraints constraints,
  required double devicePixelRatio,
  double? width,
  double? height,
}) {
  final logicalWidth =
      width ?? (constraints.hasBoundedWidth ? constraints.maxWidth : null);
  final logicalHeight =
      height ?? (constraints.hasBoundedHeight ? constraints.maxHeight : null);

  var cacheWidth = _physicalExtent(logicalWidth, devicePixelRatio);
  var cacheHeight = _physicalExtent(logicalHeight, devicePixelRatio);

  if (cacheWidth != null && cacheHeight != null) {
    if (cacheWidth >= cacheHeight) {
      cacheHeight = null;
    } else {
      cacheWidth = null;
    }
  }

  return (cacheWidth: cacheWidth, cacheHeight: cacheHeight);
}

int? _physicalExtent(double? logicalExtent, double devicePixelRatio) {
  if (logicalExtent == null ||
      !logicalExtent.isFinite ||
      logicalExtent <= 0 ||
      !devicePixelRatio.isFinite ||
      devicePixelRatio <= 0) {
    return null;
  }
  return (logicalExtent * devicePixelRatio).round();
}
