import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/utils/render_boundary_image.dart';

void main() {
  group('calculateCapturePixelRatio', () {
    test('keeps preferred ratio for a small poster', () {
      expect(
        calculateCapturePixelRatio(const Size(400, 600)),
        3,
      );
    });

    test('limits the decoded pixel count for a long poster', () {
      const size = Size(1080, 8000);
      final ratio = calculateCapturePixelRatio(size);

      expect(ratio, closeTo(math.sqrt(12000000 / (1080 * 8000)), 1e-9));
      expect(size.width * size.height * ratio * ratio, lessThanOrEqualTo(12000000.01));
    });

    test('limits the longest texture side', () {
      const size = Size(5000, 1000);
      final ratio = calculateCapturePixelRatio(
        size,
        maxPixels: 1000000000,
        maxTextureSide: 10000,
      );

      expect(ratio, 2);
    });
  });
}
