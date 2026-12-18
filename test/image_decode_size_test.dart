import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mooknote/utils/image_decode_size.dart';

void main() {
  group('calculateImageDecodeSize', () {
    test('uses physical pixels and constrains only the longer edge', () {
      final result = calculateImageDecodeSize(
        constraints: const BoxConstraints.tightFor(width: 100, height: 150),
        devicePixelRatio: 3,
      );

      expect(result.cacheWidth, isNull);
      expect(result.cacheHeight, 450);
    });

    test('uses the bounded edge when the other edge is unbounded', () {
      final result = calculateImageDecodeSize(
        constraints: const BoxConstraints(maxWidth: 120),
        devicePixelRatio: 2,
      );

      expect(result.cacheWidth, 240);
      expect(result.cacheHeight, isNull);
    });

    test('explicit rendered dimensions override layout constraints', () {
      final result = calculateImageDecodeSize(
        constraints: const BoxConstraints.tightFor(width: 500, height: 500),
        devicePixelRatio: 2,
        width: 80,
        height: 40,
      );

      expect(result.cacheWidth, 160);
      expect(result.cacheHeight, isNull);
    });

    test('ignores invalid or unbounded extents', () {
      final result = calculateImageDecodeSize(
        constraints: const BoxConstraints(),
        devicePixelRatio: 3,
      );

      expect(result.cacheWidth, isNull);
      expect(result.cacheHeight, isNull);
    });
  });
}
