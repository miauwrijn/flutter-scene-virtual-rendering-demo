import 'dart:math' as math;

import 'package:vector_math/vector_math.dart';

/// The linear color of an sRGB one, written as 0xRRGGBB.
Vector3 linearColor(int rgb) {
  double channel(int shift) {
    final c = ((rgb >> shift) & 0xFF) / 255;
    return c <= 0.04045
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  return Vector3(channel(16), channel(8), channel(0));
}
