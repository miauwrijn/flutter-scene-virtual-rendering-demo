import 'dart:math' as math;
import 'dart:typed_data';

import 'package:vector_math/vector_math.dart';

import '../rendering/colors.dart';
import 'plant_model.dart';

/// A square of grass, blade by blade.
abstract final class GrassPatch {
  /// Blades on a square metre where grass is densest.
  static const double bladesPerSquareMetre = 420;

  /// The height of a blade and its width at the root (m).
  static const double height = 0.2;
  static const double width = 0.008;

  /// The blades of a patch, split by how far from the eye they are drawn (m).
  ///
  /// Each patch ends somewhere between the two distances, so grass thins out
  /// without an edge. Past the last the ground has its color. Drawn to the
  /// horizon it would take more triangles than everything else together.
  static const List<({double share, double from, double to})> layers = [
    (share: 0.5, from: 25, to: 45),
    (share: 0.3, from: 55, to: 85),
    (share: 0.2, from: 110, to: 180),
  ];

  static const int _rows = 4;
  static const int trianglesPerBlade = 2 * (_rows - 2) + 1;

  /// A patch [size] metres wide around the origin.
  static TriangleMesh build({
    required double size,
    required double density,
    int seed = 1,
  }) {
    final random = math.Random(seed);
    final positions = <double>[], normals = <double>[], colors = <double>[];
    final indices = <int>[];
    final color = linearColor(0x7F9440);
    final blades = (size * size * bladesPerSquareMetre * density).round();
    for (var i = 0; i < blades; i++) {
      final x = (random.nextDouble() - 0.5) * size;
      final z = (random.nextDouble() - 0.5) * size;
      final toward = random.nextDouble() * 2 * math.pi;
      final along = Vector3(math.cos(toward), 0, math.sin(toward));
      final across = Vector3(-along.z, 0, along.x);
      final tall = height * (0.6 + 0.65 * random.nextDouble());
      final lean = tall * (0.15 + 0.6 * random.nextDouble());
      final shade = 0.8 + 0.4 * random.nextDouble();
      // Some blades are dry.
      final dry = random.nextDouble() < 0.12 ? 1.0 : 0.0;
      final base = positions.length ~/ 3;
      for (var row = 0; row < _rows; row++) {
        final t = row / (_rows - 1);
        final middle =
            Vector3(x, tall * t * (1 - 0.25 * t * t), z) +
            along * (lean * t * t);
        final half = width * 0.5 * (1 - t * t);
        // Mostly up, or a meadow is lit off the sides of its blades.
        final normal = (across.cross(Vector3(0, 1, 0)) * (0.45 * (1 - t)))
          ..y = 0.55 + 0.45 * t
          ..normalize();
        // Blades shade each other toward the ground.
        final light = shade * (0.35 + 0.65 * t);
        for (final side in row == _rows - 1 ? [0.0] : [-half, half]) {
          positions.addAll((middle + across * side).storage);
          normals.addAll(normal.storage);
          colors.addAll([
            color.r * light * (1 + 0.6 * dry),
            color.g * light,
            color.b * light * (1 + 0.5 * dry),
            1,
          ]);
        }
        if (row == _rows - 1) continue;
        final a = base + row * 2;
        indices.addAll([a, a + 1, a + 2]);
        if (row < _rows - 2) indices.addAll([a + 1, a + 3, a + 2]);
      }
    }
    return TriangleMesh(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      colors: Float32List.fromList(colors),
      indices: Uint32List.fromList(indices),
    );
  }
}
