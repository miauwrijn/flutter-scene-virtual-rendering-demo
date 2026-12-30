import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/gpu.dart' as gpu;
import 'package:flutter_scene/scene.dart';

/// The outline of a leaf, which cuts the quads of a crown.
abstract final class LeafMask {
  static const int _size = 256;

  static final Uint8List _pixels = _draw();

  /// For the clusters.
  static final VirtualGeometryMask mask = VirtualGeometryMask.fromRgba(
    _pixels,
    width: _size,
    height: _size,
  );

  /// For the ordinary mesh.
  static final Texture2D texture = Texture2D.fromPixels(
    _pixels,
    _size,
    _size,
    sampling: const TextureSampling(
      addressMode: gpu.SamplerAddressMode.clampToEdge,
    ),
  );

  /// White, and clear outside the leaf, which points along u.
  static Uint8List _draw() {
    final pixels = Uint8List(_size * _size * 4)
      ..fillRange(0, _size * _size * 4, 255);
    for (var y = 0; y < _size; y++) {
      for (var x = 0; x < _size; x++) {
        final v = ((y + 0.5) / _size - 0.5).abs() * 2;
        if (v > _halfWidth((x + 0.5) / _size)) {
          pixels[(y * _size + x) * 4 + 3] = 0;
        }
      }
    }
    return pixels;
  }

  static double _halfWidth(double u) {
    final widest = math.pow(0.4091, 0.9) * math.pow(0.5909, 1.3);
    final teeth = u > 0.15 && u < 0.9 ? 1 + 0.018 * math.sin(95 * u) : 1;
    final blade = 0.92 * math.pow(u, 0.9) * math.pow(1 - u, 1.3) / widest;
    return math.max(u < 0.06 ? 0.05 : 0, blade * teeth);
  }
}
