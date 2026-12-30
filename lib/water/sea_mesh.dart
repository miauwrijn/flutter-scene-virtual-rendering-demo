import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';

/// The sea around the eye: rings of squares, each ring twice as coarse and wide
/// as the one inside it.
abstract final class SeaMesh {
  /// The width of the finest squares (m).
  static const double finest = 0.5;

  /// Squares from the middle to the edge of a ring.
  static const int _half = 64;
  static const int _rings = 12;

  /// The mesh moves with the eye in steps of this, so that its vertices stay
  /// where the waves were.
  static const double step = 8;

  static double snap(double v) => (v / step).roundToDouble() * step;

  /// The texture coordinates of a vertex on the edge of a coarser ring lead to
  /// its neighbors on that edge. It has to lie halfway between the two, or the
  /// waves open a crack.
  static MeshGeometry build() {
    final positions = <double>[], seams = <double>[], indices = <int>[];
    for (var ring = 0; ring < _rings; ring++) {
      final cell = finest * (1 << ring);
      final isLast = ring == _rings - 1;
      final first = positions.length ~/ 3;
      const side = 2 * _half + 1;
      for (var row = -_half; row <= _half; row++) {
        for (var column = -_half; column <= _half; column++) {
          positions.addAll([column * cell, 0, row * cell]);
          final alongZ = !isLast && column.abs() == _half && row.isOdd;
          final alongX = !isLast && row.abs() == _half && column.isOdd;
          seams.addAll([alongX ? cell : 0, alongZ ? cell : 0]);
        }
      }
      for (var row = -_half; row < _half; row++) {
        for (var column = -_half; column < _half; column++) {
          const inner = _half ~/ 2;
          final isInside =
              math.max((column + 0.5).abs(), (row + 0.5).abs()) < inner;
          if (ring > 0 && isInside) continue;
          final a = first + (row + _half) * side + column + _half;
          indices.addAll([a, a + side, a + 1, a + 1, a + side, a + side + 1]);
        }
      }
    }
    return _TwoSided(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList([
        for (var i = 0; i < positions.length; i += 3) ...[0, 1, 0],
      ]),
      texCoords: Float32List.fromList(seams),
      indices: indices,
    );
  }
}

class _TwoSided extends MeshGeometry {
  _TwoSided({
    required super.positions,
    required super.normals,
    required super.texCoords,
    required super.indices,
  }) : super.fromArrays();

  // The waterline needs the surface from below too, and its mask goes by the
  // geometry instead of the material.
  @override
  // ignore: invalid_use_of_internal_member
  bool get isDoubleSided => true;
}
