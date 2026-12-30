import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import '../island/island_map.dart';
import '../plants/plant_model.dart';
import 'sand_relief.dart';

/// The heights of the ground at the vertices of its mesh.
class GroundGrid {
  GroundGrid._(this.heights, this.side, this.step);

  /// Samples [map] with [divisions] steps to a cell.
  factory GroundGrid.of(IslandMap map, {int divisions = 2}) {
    final side = (IslandMap.size - 1) * divisions + 1;
    final step = IslandMap.cellSize / divisions;
    final heights = Float32List(side * side);
    for (var row = 0; row < side; row++) {
      for (var column = 0; column < side; column++) {
        heights[row * side + column] = map.heightAt(
          IslandMap.originX + column * step,
          IslandMap.originZ + row * step,
        );
      }
    }
    return GroundGrid._(heights, side, step);
  }

  final Float32List heights;

  /// The vertices in a row, and the metres between two.
  final int side;
  final double step;

  /// For ReadGround() of the engine's ground_blend.glsl, with [area].
  Texture2D texture() => Texture2D.fromData(
    heights,
    side,
    side,
    format: DataTextureFormat.r32Float,
  );

  static Vector4 get area => Vector4(
    IslandMap.originX,
    IslandMap.originZ,
    1 / IslandMap.extent,
    1 / IslandMap.extent,
  );

  /// The ground as triangles, with the texture coordinates of [SandRelief].
  ///
  /// Where the sea is deeper than [deepest] metres nothing shows through it,
  /// and there is no ground.
  ///
  /// Grass hides what the relief would do to the ground under it, and rock has
  /// not the shape of sand, so those are a mesh of their own, for less to draw.
  /// The two overlap by a cell, or the relief could leave a gap between them.
  ///
  /// The sea smooths the sand under it, so the bed is part of the flat mesh. It
  /// comes up through the relief as the water gets deeper, and fills the hollows
  /// first.
  ({TriangleMesh bare, TriangleMesh covered}) meshes(
    IslandMap map, {
    double deepest = 16,
  }) {
    final cells = side - 1;
    final isCovered = Uint8List(cells * cells);
    for (var row = 0; row < cells; row++) {
      for (var column = 0; column < cells; column++) {
        final x = IslandMap.originX + (column + 0.5) * step;
        final z = IslandMap.originZ + (row + 0.5) * step;
        final isUnder =
            heights[row * side + column] > 0.4 &&
            (map.growthAt(Growth.grass, x, z) > _hidingGrass ||
                map.shareAt(GroundLayer.rock, x, z) > 0.5);
        isCovered[row * cells + column] = isUnder ? 1 : 0;
      }
    }
    bool isInner(int column, int row) {
      for (var r = row - 1; r <= row + 1; r++) {
        for (var c = column - 1; c <= column + 1; c++) {
          if (r < 0 || c < 0 || r >= cells || c >= cells) return false;
          if (isCovered[r * cells + c] == 0) return false;
        }
      }
      return true;
    }

    double corner(int c, int r, double Function(double, double) choose) {
      final at = r * side + c;
      return choose(
        choose(heights[at], heights[at + 1]),
        choose(heights[at + side], heights[at + side + 1]),
      );
    }

    return (
      bare: _mesh(
        map,
        deepest,
        (c, r) => !isInner(c, r) && corner(c, r, math.max) > _smoothBelow,
      ),
      covered: _mesh(
        map,
        deepest,
        (c, r) =>
            isCovered[r * cells + c] == 1 || corner(c, r, math.min) < _reliefTo,
        lift: _bedLift,
      ),
    );
  }

  /// The heights from the sea between which the bed rises through the relief.
  static const double _reliefTo = -0.02, _smoothBelow = -0.5;

  /// How far the flat bed lies over the middle of the relief where the ground
  /// has [height].
  static double _bedLift(double height) {
    if (height > 0.35) return 0;
    const most = SandRelief.depth / 2;
    final t = ((_reliefTo - height) / (_reliefTo - _smoothBelow)).clamp(0, 1);
    return most * (2 * t - 1);
  }

  /// The growth of grass that hides the relief of the ground.
  static const double _hidingGrass = 0.4;

  TriangleMesh _mesh(
    IslandMap map,
    double deepest,
    bool Function(int column, int row) has, {
    double Function(double height)? lift,
  }) {
    final positions = <double>[], normals = <double>[], texCoords = <double>[];
    final indices = <int>[];
    // The vertex of each point of the grid, once it is used.
    final vertices = Int32List(side * side)..fillRange(0, side * side, -1);
    int vertex(int column, int row) {
      final at = row * side + column;
      if (vertices[at] >= 0) return vertices[at];
      final x = IslandMap.originX + column * step;
      final z = IslandMap.originZ + row * step;
      final height = heights[at];
      positions.addAll([x, height + (lift?.call(height) ?? 0), z]);
      normals.addAll(map.normalAt(x, z).storage);
      texCoords.addAll([x / SandRelief.width, z / SandRelief.width]);
      return vertices[at] = positions.length ~/ 3 - 1;
    }

    for (var row = 0; row < side - 1; row++) {
      for (var column = 0; column < side - 1; column++) {
        if (!has(column, row)) continue;
        final at = row * side + column;
        final isDeep = [
          at,
          at + 1,
          at + side,
          at + side + 1,
        ].every((corner) => heights[corner] < -deepest);
        if (isDeep) continue;
        final a = vertex(column, row), b = vertex(column + 1, row);
        final c = vertex(column, row + 1), d = vertex(column + 1, row + 1);
        indices.addAll([a, c, b, b, c, d]);
      }
    }
    return TriangleMesh(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      texCoords: Float32List.fromList(texCoords),
      indices: Uint32List.fromList(indices),
    );
  }
}
