import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import '../plants/plant_model.dart';

/// The shape of a tentacle at rest: straight up, with two rows of suckers along
/// the side that faces +x.
abstract final class TentacleMesh {
  /// Metres from the root to the tip, and the radius at the root.
  static const double length = 19;
  static const double thickness = 1.05;

  static const int joints = 20;
  static const double segment = length / (joints - 1);

  static const int _around = 192;
  static const int _along = 1100;

  static double radiusAt(double t) =>
      thickness * (0.05 + 0.95 * math.pow(1 - t, 0.85));

  /// How far along each pair of suckers sits. They shrink with the arm.
  static final List<double> _suckers = () {
    final places = <double>[];
    for (var t = 0.02; t < 0.985; t += 0.62 * radiusAt(t) / length) {
      places.add(t);
    }
    return places;
  }();

  /// The texture coordinates hold the radius, which says how much light comes
  /// through, and the distance along the arm.
  static TriangleMesh build() {
    const columns = _around + 1;
    final positions = Float32List(columns * (_along + 1) * 3);
    final colors = Float32List(columns * (_along + 1) * 4);
    final texCoords = Float32List(columns * (_along + 1) * 2);
    for (var row = 0; row <= _along; row++) {
      final t = row / _along;
      for (var column = 0; column < columns; column++) {
        final i = row * columns + column;
        final angle = column % _around / _around * 2 * math.pi;
        final (offset, cup) = _surfaceAt(t, angle);
        final radius = t == 1 ? 0.0 : radiusAt(t) + offset;
        positions
          ..[i * 3] = radius * math.cos(angle)
          ..[i * 3 + 1] = t * length
          ..[i * 3 + 2] = -radius * math.sin(angle);
        colors.setAll(i * 4, _colorAt(t, angle, cup).storage);
        texCoords
          ..[i * 2] = radiusAt(t)
          ..[i * 2 + 1] = t;
      }
    }
    final indices = Uint32List(_along * _around * 6);
    var at = 0;
    for (var row = 0; row < _along; row++) {
      for (var column = 0; column < _around; column++) {
        final a = row * columns + column, b = a + columns;
        indices.setAll(at, [a, a + 1, b, a + 1, b + 1, b]);
        at += 6;
      }
    }
    return TriangleMesh(
      positions: positions,
      normals: _normals(positions, columns),
      texCoords: texCoords,
      colors: colors,
      indices: indices,
    );
  }

  /// How far the skin stands out at a point, and how much of a sucker it is,
  /// from 0 to 1.
  static (double, double) _surfaceAt(double t, double angle) {
    final radius = radiusAt(t);
    // Folds across the arm and warts on its back.
    final a = angle > math.pi ? angle - 2 * math.pi : angle;
    final back = _ease((a.abs() - 1) / 0.8);
    var offset =
        radius *
        (0.012 * math.sin(t * 420 + 1.5 * math.sin(a * 3 + t * 60)) +
            0.03 *
                back *
                math.pow(
                  math.max(
                    0,
                    math.sin(a * 13 + 4 * math.sin(t * 47)) *
                        math.sin(t * 230 + 3 * math.sin(a * 5)),
                  ),
                  2,
                ));
    var cup = 0.0;
    for (final side in const [-1, 1]) {
      // The rows are half a step apart.
      final nearest = _nearestSucker(t, side);
      final size = 0.27 * radiusAt(nearest);
      final along = (t - nearest) * length / size;
      final across = (a - side * 0.34) * radius / size;
      final d = math.sqrt(along * along + across * across);
      if (d > 1.25) continue;
      // A stalk that ends in a rim around a hollow.
      final stalk = 1 - _ease((d - 0.95) / 0.3);
      final hollow = 1 - _ease((d - 0.35) / 0.4);
      offset += size * (0.75 * stalk - 0.55 * hollow);
      cup = math.max(cup, stalk);
    }
    return (offset, cup);
  }

  static double _nearestSucker(double t, int side) {
    var low = 0, high = _suckers.length - 1;
    while (high - low > 1) {
      final middle = (low + high) ~/ 2;
      _suckers[middle] < t ? low = middle : high = middle;
    }
    double place(int i) {
      final next = _suckers[math.min(i + 1, _suckers.length - 1)];
      return side < 0 ? _suckers[i] : (_suckers[i] + next) / 2;
    }

    final candidates = [
      for (var i = math.max(0, low - 1); i <= high; i++) place(i),
    ];
    return candidates.reduce((a, b) => (a - t).abs() < (b - t).abs() ? a : b);
  }

  static Vector4 _colorAt(double t, double angle, double cup) {
    final a = angle > math.pi ? angle - 2 * math.pi : angle;
    final spots =
        math.sin(a * 5 + 3 * math.sin(t * 31)) *
        math.sin(t * 95 + 2 * math.sin(a * 3 + t * 20));
    final skin = Vector3(0.13, 0.026, 0.04)
      ..scale(1 + 0.9 * _ease((spots - 0.1) / 0.5));
    final belly = Vector3(0.5, 0.24, 0.19);
    Vector3.mix(belly, skin, _ease((a.abs() - 0.5) / 0.7), skin);
    Vector3.mix(skin, Vector3(0.62, 0.36, 0.31), cup, skin);
    return Vector4(skin.x, skin.y, skin.z, 1);
  }

  static Float32List _normals(Float32List positions, int columns) {
    final normals = Float32List(positions.length);
    final rows = positions.length ~/ 3 ~/ columns;
    Vector3 at(int row, int column) => Vector3.fromBuffer(
      positions.buffer,
      (row * columns + column) * Float32List.bytesPerElement * 3,
    );
    for (var row = 0; row < rows; row++) {
      for (var column = 0; column < columns; column++) {
        final c = column % _around;
        final along =
            at(math.min(row + 1, rows - 1), c) - at(math.max(row - 1, 0), c);
        final ring = math.min(row, rows - 2);
        final around =
            at(ring, (c + 1) % _around) - at(ring, (c - 1) % _around);
        normals.setAll(
          (row * columns + column) * 3,
          (around.cross(along)..normalize()).storage,
        );
      }
    }
    return normals;
  }

  /// The two joints a vertex follows, with their weights.
  static (List<int>, Float32List) skin(Float32List positions) {
    final joint = <int>[], weights = <double>[];
    for (var i = 1; i < positions.length; i += 3) {
      final at = (positions[i] / segment).clamp(0.0, joints - 1.001);
      final low = at.floor();
      joint.addAll([low, low + 1, 0, 0]);
      weights.addAll([1 - at + low, at - low, 0, 0]);
    }
    return (joint, Float32List.fromList(weights));
  }

  /// Places that can swell, along the arm.
  static const List<double> swellings = [0.2, 0.35, 0.5, 0.65];

  /// A morph target for each of [swellings].
  static MorphTargetData swelling(TriangleMesh mesh) {
    final count = mesh.positions.length;
    final deltas = Float32List(count * swellings.length);
    for (final (target, middle) in swellings.indexed) {
      for (var i = 0; i < count; i += 3) {
        final t = mesh.positions[i + 1] / length;
        final reach = (t - middle) / 0.07;
        final swell = 0.32 * radiusAt(t) * math.exp(-reach * reach);
        // Straight out, so that a sucker keeps its shape.
        final x = mesh.positions[i], z = mesh.positions[i + 2];
        final radius = math.max(math.sqrt(x * x + z * z), 1e-4);
        deltas
          ..[target * count + i] = swell * x / radius
          ..[target * count + i + 2] = swell * z / radius;
      }
    }
    return MorphTargetData(
      vertexCount: count ~/ 3,
      targetCount: swellings.length,
      positionDeltas: deltas,
    );
  }

  static double _ease(double t) {
    final c = t.clamp(0.0, 1.0);
    return c * c * (3 - 2 * c);
  }
}
