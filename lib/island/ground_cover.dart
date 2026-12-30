import 'dart:math' as math;
import 'dart:typed_data';

import 'archipelago.dart';
import 'value_noise.dart';

/// What the ground is made of and what grows on it at one point, each from 0
/// to 1. What [meadow], [rock] and [shell] leave is sand.
class GroundCover {
  const GroundCover({
    this.meadow = 0,
    this.rock = 0,
    this.shell = 0,
    this.grass = 0,
    this.wood = 0,
    this.palms = 0,
    this.stones = 0,
  });

  final double meadow;
  final double rock;
  final double shell;

  final double grass;

  /// Mangroves near the sea and pines higher up.
  final double wood;

  /// Palms and scrub.
  final double palms;
  final double stones;

  /// Above it pines grow in place of mangroves.
  static const double pinesFrom = 1.5;

  factory GroundCover.at(
    double x,
    double z, {
    required double height,
    required double slope,
    List<(double, double)> clearings = const [],
  }) {
    final (islet, inland) = Archipelago.nearest(x, z);
    if (height <= 0) return _underWater(x, z, islet, -height);
    final cover = switch (islet.kind) {
      IsletKind.mangrove => _onMud(x, z, inland),
      IsletKind.cay => _onSand(x, z, inland),
      IsletKind.hill => _onHill(x, z, inland, height, slope),
    };
    var open = 1.0;
    for (final (cx, cz) in clearings) {
      final dx = x - cx, dz = z - cz;
      open = math.min(open, _ramp(4, 9, math.sqrt(dx * dx + dz * dz)));
    }
    return GroundCover(
      meadow: cover.meadow,
      rock: cover.rock,
      shell: cover.shell,
      grass: cover.grass,
      wood: cover.wood * open,
      palms: cover.palms * open,
      stones: cover.stones * open,
    );
  }

  static const _ramp = ValueNoise.ramp;
  static double _broad(double x, double z) => ValueNoise.at(x, z, 46, 31);
  static double _fine(double x, double z) => ValueNoise.at(x, z, 17, 32);

  /// Sand with dark reef in patches, more of it around the mud banks.
  static GroundCover _underWater(
    double x,
    double z,
    Islet islet,
    double depth,
  ) {
    final more = islet.kind == IsletKind.mangrove ? 0.04 : 0;
    return GroundCover(
      rock:
          0.9 *
          _ramp(0.52, 0.68, ValueNoise.patches(x, z, 58, 41) + more) *
          _ramp(0.5, 1.4, depth),
    );
  }

  static GroundCover _onMud(double x, double z, double inland) {
    final up = _ramp(2, 8, inland + 5 * (_fine(x, z) - 0.5));
    final meadow = up * (1 - 0.75 * _ramp(0.45, 0.62, _broad(x, z)));
    // In places the wood hangs over the water, in others grass runs across.
    final belt = 2 + 34 * _ramp(0.42, 0.72, ValueNoise.at(x, z, 75, 41));
    final wood = _ramp(belt - 5, belt + 5, inland);
    return GroundCover(
      meadow: meadow,
      rock: up - meadow,
      grass: 1 - 0.92 * wood,
      wood: wood,
    );
  }

  /// The meadow behind a beach, with a ragged edge.
  static double _meadow(double x, double z, double inland) {
    final broad = _broad(x, z), fine = _fine(x, z);
    return _ramp(17, 28, inland + 12 * (broad - 0.5) + 5 * (fine - 0.5)) *
        (0.6 + 0.4 * fine);
  }

  static double _shells(double x, double z, double inland) =>
      0.5 *
      _ramp(0.55, 0.75, _fine(x, z)) *
      _ramp(3, 7, inland) *
      (1 - _ramp(12, 18, inland));

  static GroundCover _onSand(double x, double z, double inland) {
    final broad = _broad(x, z);
    final green = _ramp(14, 26, inland + 8 * (broad - 0.5));
    return GroundCover(
      meadow: _meadow(x, z, inland),
      shell: _shells(x, z, inland),
      grass: green * (0.55 + 0.45 * _fine(x, z)),
      palms: green * (0.35 + 0.65 * _ramp(0.35, 0.6, broad)),
      stones:
          _ramp(0.66, 0.8, broad) *
          _ramp(1, 4, inland) *
          (1 - _ramp(10, 16, inland)),
    );
  }

  /// Pines from the head of the beach up, open around bare rock and in glades.
  static GroundCover _onHill(
    double x,
    double z,
    double inland,
    double height,
    double slope,
  ) {
    final broad = _broad(x, z);
    final meadow = _meadow(x, z, inland);
    final rock = meadow * _ramp(0.55, 0.85, slope + 0.3 * (_fine(x, z) - 0.5));
    final bare = _ramp(0.6, 0.95, slope);
    final wood = height < pinesFrom + 0.3
        ? 0.0
        : _ramp(22, 34, inland) *
              (0.25 + 0.75 * _ramp(0.28, 0.5, broad)) *
              (1 - 0.8 * bare);
    return GroundCover(
      meadow: meadow - rock,
      rock: rock,
      shell: _shells(x, z, inland),
      grass:
          _ramp(15, 26, inland + 8 * (broad - 0.5)) *
          (1 - bare) *
          (1 - 0.45 * wood),
      wood: wood,
      stones: math.max(
        0.8 * bare,
        0.6 * _ramp(0.6, 0.8, broad) * _ramp(1, 4, inland),
      ),
    );
  }

  /// Writes the shares of meadow, rock, sand and shell as bytes adding to 255.
  void writeLayers(Uint8List bytes, int at) {
    final a = (meadow * 255).round(), b = (rock * 255).round();
    final d = (shell * 255).round().clamp(0, 255 - a - b);
    bytes[at] = a;
    bytes[at + 1] = b;
    bytes[at + 2] = 255 - a - b - d;
    bytes[at + 3] = d;
  }

  void writeGrowth(Uint8List bytes, int at) {
    bytes[at] = (grass * 255).round();
    bytes[at + 1] = (wood * 255).round();
    bytes[at + 2] = (palms * 255).round();
    bytes[at + 3] = (stones * 255).round();
  }
}
