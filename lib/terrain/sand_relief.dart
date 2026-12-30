import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';

/// Wind ripples and hollows in the sand, as a height map that repeats.
///
/// Clusters of the ground are split to follow it up close
/// ([VirtualGeometry.displacement]), and the ground's virtual texture darkens
/// its hollows, so both show the same grains.
abstract final class SandRelief {
  /// Metres a repeat covers.
  static const double width = 10;

  /// Metres from the lowest to the highest point.
  static const double depth = 0.09;

  /// Texels along a side.
  static const int size = 1024;

  static SurfaceDisplacement displacement(Float32List heights) =>
      SurfaceDisplacement(heights, width: size, height: size, scale: depth);

  static Texture2D texture(Float32List heights) => Texture2D.fromPixels(
    Uint8List.fromList([
      for (final height in heights)
        for (var i = 0; i < 4; i++) (height * 255).round(),
    ]),
    size,
    size,
    content: TextureContent.data,
  );

  /// Heights from 0 to 1.
  static Float32List build() {
    final bend = _Waves(3, 2, 7, 1), patches = _Waves(5, 1, 5, 1);
    final lumps = _Waves(11, 3, 14, 0.7), grit = _Waves(17, 60, 170, 0);
    final heights = Float32List(size * size);
    for (var row = 0; row < size; row++) {
      for (var column = 0; column < size; column++) {
        final u = column / size, v = row / size;
        // Whole waves to a repeat, a quarter of a metre long, that wander.
        final phase = 2 * math.pi * (11 * u + 37 * v) + 5 * bend.at(u, v);
        final wave = 0.5 + 0.5 * math.sin(phase + 0.5 * math.sin(phase));
        final ripple = math.pow(wave, 1.4) - 0.45;
        final shown = 0.35 + 0.65 * _ease((patches.at(u, v) + 0.6) / 1.2);
        heights[row * size + column] =
            (0.5 +
                    0.36 * ripple * shown +
                    0.26 * lumps.at(u, v) +
                    0.025 * grit.at(u, v))
                .clamp(0.0, 1.0);
      }
    }
    return heights;
  }

  static double _ease(double t) {
    final c = t.clamp(0.0, 1.0);
    return c * c * (3 - 2 * c);
  }
}

/// A sum of sines in all directions that repeats over 0 to 1.
class _Waves {
  /// Frequencies lie between [lowest] and [highest]. The higher ones are weaker
  /// by the power [falloff].
  _Waves(int seed, double lowest, double highest, double falloff) {
    final random = math.Random(seed);
    var power = 0.0;
    for (var i = 0; i < 12; i++) {
      final f = lowest + (highest - lowest) * random.nextDouble();
      final toward = random.nextDouble() * 2 * math.pi;
      final weight = math.pow(f, -falloff).toDouble();
      power += weight * weight;
      _terms.add((
        (f * math.cos(toward)).roundToDouble(),
        (f * math.sin(toward)).roundToDouble(),
        random.nextDouble() * 2 * math.pi,
        weight,
      ));
    }
    _scale = 1 / math.sqrt(power);
  }

  final List<(double, double, double, double)> _terms = [];
  late final double _scale;

  /// Mostly from -1 to 1.
  double at(double u, double v) {
    var sum = 0.0;
    for (final (fu, fv, phase, weight) in _terms) {
      sum += weight * math.sin(2 * math.pi * (fu * u + fv * v) + phase);
    }
    return sum * _scale;
  }
}
