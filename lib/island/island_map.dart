import 'dart:math' as math;
import 'dart:typed_data';

import 'package:vector_math/vector_math.dart';

import 'archipelago.dart';
import 'ground_cover.dart';

/// The layers of the ground, in the order of the textures.
enum GroundLayer { meadow, rock, sand, shell }

/// What grows in a cell, each from 0 to 1.
enum Growth { grass, wood, palms, stones }

/// The islands on a square grid: their heights, what the ground is made of and
/// what grows on it.
///
/// The sea's surface is at a height of 0. Positions are metres in the world.
class IslandMap {
  IslandMap._(this.heights, this.layers, this.growth);

  /// Cells along a side.
  static const int size = 431;

  /// The width of a cell.
  static const double cellSize = 4;
  static const double extent = (size - 1) * cellSize;

  /// The middle of the first cell.
  static const double originX = -extent / 2;
  static const double originZ = -700;

  /// The depth of the sea around the map.
  static const double seaDepth = 60;

  /// Metres above the sea, row by row from the origin.
  final Float32List heights;

  /// The share of each [GroundLayer], four bytes a cell that add up to 255.
  final Uint8List layers;

  /// How much of each [Growth], four bytes a cell.
  final Uint8List growth;

  /// Makes the islands. Takes about a second, so do it on another isolate.
  /// Nothing tall grows within a few metres of [clearings].
  factory IslandMap.generate({List<(double, double)> clearings = const []}) {
    final map = IslandMap._(
      Float32List(size * size),
      Uint8List(size * size * 4),
      Uint8List(size * size * 4),
    );
    for (var row = 0; row < size; row++) {
      for (var column = 0; column < size; column++) {
        map.heights[row * size + column] = Archipelago.heightAt(
          originX + column * cellSize,
          originZ + row * cellSize,
        );
      }
    }
    for (var row = 0; row < size; row++) {
      for (var column = 0; column < size; column++) {
        final x = originX + column * cellSize, z = originZ + row * cellSize;
        final cover = GroundCover.at(
          x,
          z,
          height: map.heights[row * size + column],
          slope: map.slopeAt(x, z),
          clearings: clearings,
        );
        final at = (row * size + column) * 4;
        cover.writeLayers(map.layers, at);
        cover.writeGrowth(map.growth, at);
      }
    }
    return map;
  }

  static bool contains(double x, double z) =>
      x >= originX &&
      z >= originZ &&
      x <= originX + extent &&
      z <= originZ + extent;

  double _cell(int column, int row) =>
      heights[row.clamp(0, size - 1) * size + column.clamp(0, size - 1)];

  /// The height at a point, smooth across the cells.
  double heightAt(double x, double z) => _heightAndSlope(x, z).$1;

  /// Metres the ground rises in a metre.
  double slopeAt(double x, double z) {
    final (_, dx, dz) = _heightAndSlope(x, z);
    return math.sqrt(dx * dx + dz * dz);
  }

  Vector3 normalAt(double x, double z) {
    final (_, dx, dz) = _heightAndSlope(x, z);
    return Vector3(-dx, 1, -dz)..normalize();
  }

  /// The height and its slope along x and z, from a Catmull-Rom spline.
  (double, double, double) _heightAndSlope(double x, double z) {
    final fx = (x - originX) / cellSize, fz = (z - originZ) / cellSize;
    final column = fx.floor(), row = fz.floor();
    final tx = fx - column, tz = fz - row;
    var height = 0.0, dx = 0.0, dz = 0.0;
    for (var j = 0; j < 4; j++) {
      final a = _cell(column - 1, row - 1 + j);
      final b = _cell(column, row - 1 + j);
      final c = _cell(column + 1, row - 1 + j);
      final d = _cell(column + 2, row - 1 + j);
      final along = _spline(a, b, c, d, tx);
      height += _weight(j, tz) * along;
      dx += _weight(j, tz) * _splineSlope(a, b, c, d, tx);
      dz += _weightSlope(j, tz) * along;
    }
    return (height, dx / cellSize, dz / cellSize);
  }

  static double _spline(double a, double b, double c, double d, double t) =>
      a * _weight(0, t) +
      b * _weight(1, t) +
      c * _weight(2, t) +
      d * _weight(3, t);

  static double _splineSlope(
    double a,
    double b,
    double c,
    double d,
    double t,
  ) =>
      a * _weightSlope(0, t) +
      b * _weightSlope(1, t) +
      c * _weightSlope(2, t) +
      d * _weightSlope(3, t);

  static double _weight(int i, double t) => switch (i) {
    0 => ((2 - t) * t - 1) * t / 2,
    1 => ((3 * t - 5) * t * t + 2) / 2,
    2 => ((4 - 3 * t) * t + 1) * t / 2,
    _ => (t - 1) * t * t / 2,
  };

  static double _weightSlope(int i, double t) => switch (i) {
    0 => ((4 - 3 * t) * t - 1) / 2,
    1 => (9 * t - 10) * t / 2,
    2 => ((8 - 9 * t) * t + 1) / 2,
    _ => (3 * t - 2) * t / 2,
  };

  /// How much of [kind] grows at a point, from 0 to 1.
  double growthAt(Growth kind, double x, double z) =>
      _shareAt(growth, kind.index, x, z);

  /// How much of the ground at a point is [layer], from 0 to 1.
  double shareAt(GroundLayer layer, double x, double z) =>
      _shareAt(layers, layer.index, x, z);

  static double _shareAt(Uint8List cells, int channel, double x, double z) {
    final fx = (x - originX) / cellSize, fz = (z - originZ) / cellSize;
    final column = fx.floor(), row = fz.floor();
    if (column < 0 || row < 0 || column >= size - 1 || row >= size - 1) {
      return 0;
    }
    final tx = fx - column, tz = fz - row;
    double cell(int c, int r) => cells[(r * size + c) * 4 + channel] / 255;
    return (cell(column, row) * (1 - tx) + cell(column + 1, row) * tx) *
            (1 - tz) +
        (cell(column, row + 1) * (1 - tx) + cell(column + 1, row + 1) * tx) *
            tz;
  }
}
