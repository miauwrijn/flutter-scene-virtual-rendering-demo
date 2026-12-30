import 'dart:math' as math;
import 'dart:typed_data';

/// The noise that shapes the clouds: a cube that repeats, as slices side by side
/// in one picture (`VolumeNoise` in shaders/sky/clouds.glsl).
///
/// Red is Perlin noise with rounded billows, green and blue are cells of two
/// sizes.
abstract final class CloudNoise {
  static const int _size = 64;
  static const int _slicesPerRow = 8;

  /// A slice with a border of the far side, so that filtering wraps.
  static const int _slice = _size + 2;

  /// The width and height of the picture.
  static const int pictureSize = _slice * _slicesPerRow;

  /// Four bytes a texel. Takes about a second.
  static Uint8List build() {
    final cells = [
      for (final (i, count) in const [4, 8, 16, 32].indexed)
        _Cells(count, i + 8).sample(_size),
    ];
    final perlin = _Perlin(7);
    final cube = Uint8List(_size * _size * _size * 3);
    var at = 0;
    for (var z = 0; z < _size; z++) {
      for (var y = 0; y < _size; y++) {
        for (var x = 0; x < _size; x++) {
          final i = (z * _size + y) * _size + x;
          final [c4, c8, c16, c32] = [for (final c in cells) c[i]];
          final billows = c4 * 0.625 + c8 * 0.25 + c16 * 0.125;
          final smooth = perlin.octaves(
            (x + 0.5) / _size,
            (y + 0.5) / _size,
            (z + 0.5) / _size,
          );
          cube
            ..[at++] = _byte((smooth - billows + 1) / (2 - billows))
            ..[at++] = _byte(c8 * 0.625 + c16 * 0.25 + c32 * 0.125)
            ..[at++] = _byte(c16 * 0.625 + c32 * 0.25 + c8 * 0.125);
        }
      }
    }
    return _layOut(cube);
  }

  static int _byte(double v) => (v.clamp(0, 1) * 255).round();

  static Uint8List _layOut(Uint8List cube) {
    final picture = Uint8List(pictureSize * pictureSize * 4);
    for (var row = 0; row < pictureSize; row++) {
      for (var column = 0; column < pictureSize; column++) {
        final slice = row ~/ _slice * _slicesPerRow + column ~/ _slice;
        final x = (column % _slice - 1) % _size;
        final y = (row % _slice - 1) % _size;
        final from = ((slice * _size + y) * _size + x) * 3;
        final to = (row * pictureSize + column) * 4;
        picture
          ..[to] = cube[from]
          ..[to + 1] = cube[from + 1]
          ..[to + 2] = cube[from + 2]
          ..[to + 3] = 255;
      }
    }
    return picture;
  }
}

/// Worley noise: a point in each cell, and the distance to the nearest.
class _Cells {
  _Cells(this.count, int seed) {
    final random = math.Random(seed);
    for (var i = 0; i < _points.length; i++) {
      _points[i] = random.nextDouble();
    }
  }

  final int count;
  late final Float32List _points = Float32List(count * count * count * 3);

  /// 1 at the points down to 0 away from them, in a cube of [size].
  Float32List sample(int size) {
    final values = Float32List(size * size * size);
    var at = 0;
    for (var z = 0; z < size; z++) {
      for (var y = 0; y < size; y++) {
        for (var x = 0; x < size; x++) {
          values[at++] = _at(
            (x + 0.5) / size * count,
            (y + 0.5) / size * count,
            (z + 0.5) / size * count,
          );
        }
      }
    }
    return values;
  }

  double _at(double x, double y, double z) {
    final cx = x.floor(), cy = y.floor(), cz = z.floor();
    var nearest = 9.0;
    for (var iz = cz - 1; iz <= cz + 1; iz++) {
      for (var iy = cy - 1; iy <= cy + 1; iy++) {
        for (var ix = cx - 1; ix <= cx + 1; ix++) {
          final cell =
              ((iz % count * count + iy % count) * count + ix % count) * 3;
          final dx = ix + _points[cell] - x;
          final dy = iy + _points[cell + 1] - y;
          final dz = iz + _points[cell + 2] - z;
          nearest = math.min(nearest, dx * dx + dy * dy + dz * dz);
        }
      }
    }
    return 1 - math.min(math.sqrt(nearest) / 0.95, 1);
  }
}

/// Perlin noise that repeats.
class _Perlin {
  _Perlin(int seed)
    : _order = List.generate(256, (i) => i)..shuffle(math.Random(seed));

  final List<int> _order;

  /// Four octaves from 0 to 1, of a cube of width 1.
  double octaves(double x, double y, double z) {
    var sum = 0.0, amplitude = 0.5;
    for (var period = 4; period <= 32; period *= 2) {
      sum += amplitude * _at(x * period, y * period, z * period, period);
      amplitude *= 0.5;
    }
    return sum / 0.9375 * 0.5 + 0.5;
  }

  double _at(double x, double y, double z, int period) {
    final ix = x.floor(), iy = y.floor(), iz = z.floor();
    final fx = x - ix, fy = y - iy, fz = z - iz;
    var sum = 0.0;
    for (var corner = 0; corner < 8; corner++) {
      final dx = corner & 1, dy = corner >> 1 & 1, dz = corner >> 2;
      final hash = _hash(
        (ix + dx) % period,
        (iy + dy) % period,
        (iz + dz) % period,
      );
      sum +=
          _ease(dx == 0 ? 1 - fx : fx) *
          _ease(dy == 0 ? 1 - fy : fy) *
          _ease(dz == 0 ? 1 - fz : fz) *
          _gradient(hash, fx - dx, fy - dy, fz - dz);
    }
    return sum * 0.9;
  }

  int _hash(int x, int y, int z) =>
      _order[(_order[(_order[x] + y) & 255] + z) & 255] % 12;

  static double _ease(double t) => t * t * t * (t * (t * 6 - 15) + 10);

  /// Along one of the twelve diagonals of the sides of a cube.
  static double _gradient(int hash, double x, double y, double z) {
    final (a, b) = switch (hash ~/ 4) {
      0 => (x, y),
      1 => (x, z),
      _ => (y, z),
    };
    return (hash.isEven ? a : -a) + (hash & 2 == 0 ? b : -b);
  }
}
