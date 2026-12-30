import 'dart:math' as math;

/// Noise from an integer hash, which gives the same island on every machine
/// and in the browser.
abstract final class ValueNoise {
  /// A value from 0 to 1 for a point of the integer grid.
  static double lattice(int x, int y, int salt) {
    var h = _multiply(x, 0x27d4eb2d);
    h = h ^ _multiply(y, 0x165667b1);
    h = h ^ _multiply(salt, 0x1e3779b1);
    h ^= h >> 15;
    h = _multiply(h, 0x2c1b3c6d);
    h ^= h >> 13;
    h = _multiply(h, 0x297a2d39);
    h ^= h >> 16;
    return (h & 0xffffff) / 0x1000000;
  }

  /// The low 31 bits of a product. In two halves, as the browser's numbers have
  /// 53 bits.
  static int _multiply(int a, int b) {
    a &= 0x7fffffff;
    final high = (a * (b >> 16)) & 0x7fff;
    return (high * 0x10000 + a * (b & 0xffff)) & 0x7fffffff;
  }

  /// Smooth noise from 0 to 1 whose features are about [scale] wide.
  static double at(double x, double y, double scale, int salt) {
    final fx = x / scale, fy = y / scale;
    final ix = fx.floor(), iy = fy.floor();
    final tx = ramp(0, 1, fx - ix), ty = ramp(0, 1, fy - iy);
    final a = lattice(ix, iy, salt), b = lattice(ix + 1, iy, salt);
    final c = lattice(ix, iy + 1, salt), d = lattice(ix + 1, iy + 1, salt);
    return a + (b - a) * tx + (c - a) * ty + (a - b - c + d) * tx * ty;
  }

  /// Four octaves, each turned from the last and bent, so that no direction of
  /// the grid shows.
  static double patches(double x, double y, double scale, int salt) {
    final bend = scale * 0.7;
    var px = x + bend * (at(x, y, scale * 1.3, salt + 1) - 0.5);
    var py = y + bend * (at(x, y, scale * 1.3, salt + 2) - 0.5);
    var sum = 0.0, amplitude = 0.5, size = scale;
    for (var i = 0; i < 4; i++) {
      (px, py) = (0.8 * px - 0.6 * py, 0.6 * px + 0.8 * py);
      sum += amplitude * at(px, py, size, salt + 3 + i);
      amplitude *= 0.5;
      size *= 0.53;
    }
    return sum / 0.9375;
  }

  /// 0 below [from], 1 above [to] and smooth between them.
  static double ramp(double from, double to, double x) {
    final t = math.min(math.max((x - from) / (to - from), 0.0), 1.0);
    return t * t * (3 - 2 * t);
  }
}
