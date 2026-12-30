import 'dart:math' as math;

import 'value_noise.dart';

/// What an islet is made of.
enum IsletKind {
  /// A mud bank a hand above the tide, under a closed wood.
  mangrove,

  /// Sand with beaches, palms and scrub.
  cay,

  /// Old rock with a beach around it, and pines over its hills.
  hill,
}

/// An ellipse that noise frays into an island.
class Islet {
  const Islet(this.kind, this.x, this.z, this.length, this.width, this.turn);

  final IsletKind kind;

  /// The middle.
  final double x;
  final double z;

  /// Half the length and half the width.
  final double length;
  final double width;

  /// The direction of the length in radians, from x to z.
  final double turn;
}

/// The heights of a group of islands in a lagoon, in metres above the sea.
///
/// A function of the position alone. `IslandMap` samples it.
abstract final class Archipelago {
  static const _mangrove = IsletKind.mangrove;
  static const _cay = IsletKind.cay;
  static const _hill = IsletKind.hill;

  /// The rocks of an islet follow from its place in the list.
  static const List<Islet> islets = [
    Islet(_cay, 20, -4, 158, 100, 0.284),
    Islet(_mangrove, -310, -62, 205, 36, 0.644),
    Islet(_mangrove, -330, 42, 225, 42, 0.644),
    Islet(_mangrove, -335, 152, 235, 38, 0.644),
    Islet(_mangrove, -345, 262, 180, 34, 0.644),
    Islet(_mangrove, -10, 262, 135, 78, 0.451),
    Islet(_cay, 330, 180, 140, 44, 0.347),
    Islet(_cay, 400, 340, 85, 46, -0.927),
    Islet(_cay, 190, 520, 112, 42, -0.284),
    Islet(_cay, -80, 570, 72, 36, 0.644),
    Islet(_mangrove, -330, 500, 90, 40, 0.644),
    Islet(_cay, 390, -170, 74, 34, 0.644),
    Islet(_cay, 520, 40, 46, 26, 0.927),
    Islet(_hill, 170, 760, 215, 150, 0.284),
    Islet(_hill, 510, 720, 66, 46, -0.644),
    Islet(_cay, 600, 230, 70, 34, 0.927),
    Islet(_cay, 150, -330, 54, 27, 0.284),
    Islet(_mangrove, -200, -230, 88, 34, 0.644),
    Islet(_cay, -520, 330, 60, 30, 0.927),
    Islet(_cay, 60, 440, 46, 27, -0.284),
    Islet(_cay, 560, 480, 62, 30, -0.927),
    Islet(_cay, -190, 730, 66, 32, 0.644),
  ];

  // The lagoon that the shallows fill, with the open sea past it.
  static const double _lagoonX = 20, _lagoonZ = 170;
  static const double _lagoonLength = 610, _lagoonWidth = 560;

  /// The islet nearest to a point, and how many metres the point is inland of
  /// its shore. Negative at sea.
  static (Islet, double) nearest(double x, double z) {
    var best = islets.first;
    var inland = double.negativeInfinity;
    for (final islet in islets) {
      final d = _inlandOf(islet, x, z);
      if (d > inland) (best, inland) = (islet, d);
    }
    return (best, inland);
  }

  static double _inlandOf(Islet islet, double x, double z) {
    // Mud banks are all creeks.
    final fray = islet.kind == _mangrove ? 1.0 : 0.6;
    final dx = x + fray * 46 * (ValueNoise.at(x, z, 85, 1) - 0.5) - islet.x;
    final dz = z + fray * 46 * (ValueNoise.at(x, z, 85, 2) - 0.5) - islet.z;
    final ux = math.cos(islet.turn), uz = math.sin(islet.turn);
    final along = (dx * ux + dz * uz) / islet.length;
    final across = (dz * ux - dx * uz) / islet.width;
    return (1 - math.sqrt(along * along + across * across)) * islet.width +
        fray * 14 * (ValueNoise.at(x, z, 34, 3) - 0.5) +
        fray * 5 * (ValueNoise.at(x, z, 12, 4) - 0.5);
  }

  static double heightAt(double x, double z) {
    final (islet, inland) = nearest(x, z);
    if (inland <= 0) return -_depthAt(x, z, -inland);
    if (islet.kind == _mangrove) {
      return 0.55 * ValueNoise.ramp(0, 16, inland) +
          0.5 *
              (ValueNoise.at(x, z, 24, 5) - 0.42) *
              ValueNoise.ramp(4, 20, inland);
    }
    // A beach at one in sixteen with a low dune behind it.
    final beach =
        0.062 * math.min(inland, 20.0) + 0.7 * ValueNoise.ramp(18, 34, inland);
    if (islet.kind == _cay) {
      return beach +
          0.8 * ValueNoise.at(x, z, 40, 6) * ValueNoise.ramp(20, 50, inland);
    }
    // Several tops with saddles between them.
    final rise =
        0.3 *
        (islet.width - 14) *
        ValueNoise.ramp(16, 0.87 * islet.width, inland);
    final tops =
        0.3 +
        ValueNoise.ramp(0.2, 0.8, ValueNoise.at(x, z, 105, 7)) +
        0.25 * (ValueNoise.at(x, z, 41, 8) - 0.5);
    return beach + rise * tops;
  }

  /// The depth of the sea [out] metres from the nearest shore.
  static double _depthAt(double x, double z, double out) {
    // Wading depth for tens of metres, then the floor of the lagoon.
    final slope = 0.085 * out / (1 + out / 60);
    final bank =
        ValueNoise.at(x, z, 95, 11) * 0.7 + ValueNoise.at(x, z, 37, 12) * 0.3;
    final shoal = (bank - 0.5) * 5.5 * ValueNoise.ramp(20, 70, out);
    final lagoon = math.max(slope - shoal, 0.9 * ValueNoise.ramp(0, 16, out));
    // Past the rim of the lagoon the floor falls away.
    final rx = (x - _lagoonX) / _lagoonLength;
    final rz = (z - _lagoonZ) / _lagoonWidth;
    final rim =
        (math.sqrt(rx * rx + rz * rz) - 1) * _lagoonWidth +
        90 * (ValueNoise.at(x, z, 160, 13) - 0.5);
    return lagoon +
        48 * ValueNoise.ramp(-20, 250, rim) * ValueNoise.ramp(25, 150, out);
  }

  /// From (x, z) toward negative z, the first point no more than [inland]
  /// metres from the shore.
  static (double, double) southShore(double x, double z, double inland) {
    while (nearest(x, z).$2 > inland) {
      z -= 0.25;
    }
    return (x, z);
  }
}
