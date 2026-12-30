import 'dart:math' as math;

import 'package:vector_math/vector_math.dart';

import '../island/archipelago.dart';

/// A place to look from.
class Viewpoint {
  Viewpoint(this.name, this.eye, this.target, {this.fieldOfView = 60});

  final String name;
  final Vector3 eye;
  final Vector3 target;

  /// Vertical, in degrees.
  final double fieldOfView;

  double get yaw => math.atan2(eye.x - target.x, eye.z - target.z);

  double get pitch {
    final d = target - eye;
    return math.atan2(d.y, math.sqrt(d.x * d.x + d.z * d.z));
  }

  static final (double, double) _beach = Archipelago.southShore(-62, 0, 4);
  static final (double, double) _palms = Archipelago.southShore(270, 170, 5);
  static final (double, double) _pines = Archipelago.southShore(110, 760, 9);

  /// Where an eye stands on land, so that nothing tall grows in its way.
  static final List<(double, double)> clearings = [_beach, _palms, _pines];

  static final List<Viewpoint> all = [
    Viewpoint(
      'Islands',
      Vector3(-560, 108, -400),
      Vector3(-60, -7, 190),
      fieldOfView: 55,
    ),
    _standing('Beach', _beach, 1.7, Vector3(90, 0.3, -6)),
    Viewpoint('Wreck', Vector3(24, 2.6, -112), Vector3(66, 6, -140)),
    Viewpoint('Tentacles', Vector3(92, 2.6, -171), Vector3(68, 6.5, -143)),
    _channel(),
    _standing('Palms', _palms, 3.4, Vector3(60, 1.2, 24)),
    Viewpoint('Pine island', Vector3(-90, 27, 430), Vector3(170, 19, 740)),
    _standing('Pines', _pines, 8, Vector3(60, 5, 70)),
    Viewpoint('Lagoon', Vector3(-60, 37, -190), Vector3(70, 0, 40)),
  ];

  /// An eye [height] metres over the ground at a point, looking [along].
  static Viewpoint _standing(
    String name,
    (double, double) at,
    double height,
    Vector3 along,
  ) {
    final (x, z) = at;
    final eye = Vector3(x, Archipelago.heightAt(x, z) + height, z);
    return Viewpoint(name, eye, eye + along);
  }

  /// On the water between two mud banks, where it is deepest.
  static Viewpoint _channel() {
    var eye = Vector3.zero();
    var deepest = 0.0;
    for (var t = 0.0; t <= 1; t += 0.02) {
      final x = -380 - 30 * t, z = -110 + 100 * t;
      final height = Archipelago.heightAt(x, z);
      if (height < deepest) {
        deepest = height;
        eye = Vector3(x, 1.8, z);
      }
    }
    return Viewpoint('Channel', eye, eye + Vector3(80, 0.8, 60));
  }
}
