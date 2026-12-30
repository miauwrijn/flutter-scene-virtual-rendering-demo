import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import '../plants/plant_model.dart';
import '../rendering/bake_cache.dart';
import 'tentacle_mesh.dart';

/// Something large that lives beside the wreck. Its arms are one skinned mesh of
/// virtual geometry, with morph targets that swell in turn.
class Tentacles {
  Tentacles._(this._arms) {
    for (final arm in _arms) {
      node.add(arm.node);
    }
  }

  final Node node = Node(name: 'Tentacles');
  final List<_Arm> _arms;

  /// Where the arms rise from the bed, the way they lean in degrees, and their
  /// size.
  static const List<(double x, double z, double toward, double size)> _places =
      [
        (76, -150, 135, 1),
        (56, -153, 80, 0.85),
        (90, -138, 175, 0.9),
        (41, -143, 25, 0.7),
        (97, -156, 150, 0.62),
        (66, -165, 100, 0.75),
      ];

  static Future<Tentacles> load(BakeCache cache) async {
    final mesh = await compute((_) => TentacleMesh.build(), null);
    final clusters = await loadFmatMaterial('assets/materials/flesh.fmat');
    const reach = TentacleMesh.length + 2;
    final bounds = Aabb3.minMax(Vector3.all(-reach), Vector3.all(reach));
    final geometry = await cache.skinnedGeometry(
      'tentacle',
      sources: mesh.arrays,
      bounds: bounds,
      bake: () => _bake(mesh, bounds),
    );
    final material = PhysicallyBasedMaterial()
      ..metallicFactor = 0
      ..roughnessFactor = 0.3
      ..virtualGeometryMaterial = clusters;
    return Tentacles._([
      for (final (i, place) in _places.indexed)
        _Arm(geometry, material, place, phase: i * 1.9),
    ]);
  }

  static Future<SkinnedVirtualGeometry> _bake(TriangleMesh mesh, Aabb3 bounds) {
    final (joints, weights) = TentacleMesh.skin(mesh.positions);
    return SkinnedVirtualGeometry.bake(
      positions: mesh.positions,
      normals: mesh.normals,
      texCoords: mesh.texCoords,
      colors: mesh.colors,
      indices: mesh.indices,
      joints: joints,
      weights: weights,
      morphTargets: TentacleMesh.swelling(mesh),
      bounds: bounds,
      fallbackError: 0.03,
    );
  }

  void update(double seconds) {
    for (final arm in _arms) {
      arm.pose(seconds);
    }
  }
}

class _Arm {
  _Arm(
    SkinnedVirtualGeometry geometry,
    PhysicallyBasedMaterial material,
    (double, double, double, double) place, {
    required this.phase,
  }) {
    final (x, z, toward, size) = place;
    node.localTransform = Matrix4.translationValues(x, -4 * size, z)
      ..rotateY(-radians(toward))
      ..scaleByDouble(size, size, size, 1);
    final skin = Skin();
    var parent = node;
    for (var i = 0; i < TentacleMesh.joints; i++) {
      final joint = Node();
      parent.add(joint);
      _joints.add(parent = joint);
      skin.joints.add(joint);
      skin.inverseBindMatrices.add(
        Matrix4.translationValues(0, -i * TentacleMesh.segment, 0),
      );
    }
    node
      ..mesh = Mesh(geometry, material)
      ..skin = skin
      ..contributesToGlobalIllumination = false;
  }

  final double phase;
  final Node node = Node(name: 'Tentacle');
  final List<Node> _joints = [];

  void pose(double seconds) {
    for (var i = 0; i < TentacleMesh.swellings.length; i++) {
      final wave = math.sin(seconds * 1.6 + phase - i * 1.3);
      node.setMorphWeight(i, wave > 0 ? wave * wave : 0);
    }
    // A slow curl over the whole arm, under waves that run to the tip.
    final curl = 0.5 + 0.5 * math.sin(seconds * 0.23 + phase * 1.7);
    for (final (i, joint) in _joints.indexed) {
      final t = i / (_joints.length - 1);
      final wave = seconds * 0.9 + phase - i * 0.42;
      // Positive leans toward the suckers.
      final lean =
          0.035 +
          (0.02 + 0.32 * curl) * t * t * t +
          (0.015 + 0.09 * t) * math.sin(wave);
      final sideways = (0.01 + 0.07 * t) * math.cos(wave * 0.7 + phase);
      joint.localTransform =
          Matrix4.translationValues(0, i == 0 ? 0 : TentacleMesh.segment, 0)
            ..rotateZ(-lean)
            ..rotateX(sideways);
    }
  }
}
