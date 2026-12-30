import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart';

/// The shape of the sand, from the heights of its scan.
///
/// Clusters of the ground are split to follow it up close
/// ([VirtualGeometry.displacement]). It is laid out as
/// shaders/terrain/hex_tiling.glsl lays out the scan's color, so every bump lies
/// under its own picture.
abstract final class SandRelief {
  /// Metres a repeat of the scan covers.
  static const double tiling = 3.2;

  /// Metres from the lowest to the highest point of the scan.
  static const double depth = 0.1;

  /// Repeats of the scan before its layout repeats too.
  static const int repeats = 4;

  /// The largest turn of a hexagon, 1 being half a circle.
  static const double turn = 0.06;

  /// Metres a repeat of the relief covers.
  static const double width = tiling * repeats;

  /// Texels along a side.
  static const int size = 1024;

  static const int _tileSize = size ~/ repeats;

  static Future<SurfaceDisplacement> load() async {
    final file = await rootBundle.load('assets/textures/ground_surface.jpg');
    final codec = await ui.instantiateImageCodec(file.buffer.asUint8List());
    final image = (await codec.getNextFrame()).image;
    final pixels = (await image.toByteData())!.buffer.asUint8List();
    final side = image.width;
    image.dispose();
    codec.dispose();
    final heights = await compute(_build, (pixels: pixels, side: side));
    return SurfaceDisplacement(
      heights,
      width: size,
      height: size,
      scale: depth,
    );
  }

  static Float32List _build(({Uint8List pixels, int side}) atlas) =>
      layOut(_sandOf(atlas.pixels, atlas.side));

  /// The heights of the sand, the lower left of the four scans in a picture.
  static Float32List _sandOf(Uint8List pixels, int side) {
    final step = side ~/ 2 ~/ _tileSize;
    final tile = Float32List(_tileSize * _tileSize);
    for (var row = 0; row < _tileSize; row++) {
      for (var column = 0; column < _tileSize; column++) {
        var sum = 0;
        for (var y = 0; y < step; y++) {
          final line = (side ~/ 2 + row * step + y) * side + column * step;
          for (var x = 0; x < step; x++) {
            sum += pixels[(line + x) * 4 + 2];
          }
        }
        tile[row * _tileSize + column] = sum / (step * step * 255);
      }
    }
    return tile;
  }

  /// Lays out [tile], a repeat of the scan, over the whole relief. The same
  /// steps as MakeHexTiles, HexWeights and ReadLayer in the shaders.
  @visibleForTesting
  static Float32List layOut(Float32List tile) {
    final mean = tile.reduce((a, b) => a + b) / tile.length;
    double read(double u, double v) {
      final x = u * _tileSize - 0.5, y = v * _tileSize - 0.5;
      final x0 = x.floor(), y0 = y.floor();
      final fx = x - x0, fy = y - y0;
      double at(int x, int y) =>
          tile[(y % _tileSize) * _tileSize + x % _tileSize];
      return (at(x0, y0) * (1 - fx) + at(x0 + 1, y0) * fx) * (1 - fy) +
          (at(x0, y0 + 1) * (1 - fx) + at(x0 + 1, y0 + 1) * fx) * fy;
    }

    final heights = Float32List(size * size);
    for (var row = 0; row < size; row++) {
      final v = (row + 0.5) / _tileSize;
      for (var column = 0; column < size; column++) {
        final u = (column + 0.5) / _tileSize;
        final x = 3.5 * u - 2 * v, y = 4 * v;
        final cellX = x.floor(), cellY = y.floor();
        final fx = x - cellX, fy = y - cellY;
        final s = 1 - fx - fy < 0 ? 1 : 0;
        final side = 2.0 * s - 1;
        final shares = [-(1 - fx - fy) * side, s - fy * side, s - fx * side];
        final corners = [
          (cellX + s, cellY + s),
          (cellX + s, cellY + 1 - s),
          (cellX + 1 - s, cellY + s),
        ];
        var total = 0.0, squares = 0.0, sum = 0.0;
        for (var i = 0; i < 3; i++) {
          final (cx, cy) = corners[i];
          final (shiftU, shiftV, turned) = _hash(cx, cy);
          final angle = (turned * 2 - 1) * math.pi * turn;
          final cos = math.cos(angle), sin = math.sin(angle);
          final centerU = (cx + 0.5 * cy) / 3.5, centerV = cy / 4;
          final du = u - centerU, dv = v - centerV;
          final height = read(
            cos * du - sin * dv + centerU + shiftU,
            sin * du + cos * dv + centerV + shiftV,
          );
          final share =
              math.pow(shares[i], 7) * (0.4 + 0.6 * math.max(height, 1e-3));
          total += share;
          squares += share * share;
          sum += share * height;
        }
        // Blending takes contrast away, which is put back about the mean.
        heights[row * size +
            column] = (mean + (sum / total - mean) * total / math.sqrt(squares))
            .clamp(0.0, 1.0);
      }
    }
    return heights;
  }

  /// HexHash, in whole numbers so that both come out the same.
  static (double, double, double) _hash(int x, int y) {
    final around = (y / (4 * repeats)).floor();
    y -= 4 * repeats * around;
    x = (x + 2 * repeats * around) % (7 * repeats ~/ 2);
    int mix(int n) => (34 * n + 1) * n % 289;
    final a = mix(mix(x) + y), b = mix(a), c = mix(b);
    return (a / 289, b / 289, c / 289);
  }
}
