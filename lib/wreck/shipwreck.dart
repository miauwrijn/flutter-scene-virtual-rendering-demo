import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import '../rendering/bake_cache.dart';

/// An old ship that ran aground, with holes in its hull that let the light in.
abstract final class Shipwreck {
  static const String _model = 'assets/models/shipwreck.glb';

  /// Where its keel lies.
  static final Vector3 position = Vector3(62, -0.6, -134);

  /// Turned toward the beach, down by the bow, and over on its side.
  static final Matrix4 _place = Matrix4.translation(position)
    ..rotateY(radians(118))
    ..rotateX(radians(5))
    ..rotateZ(radians(-17));

  /// Loads the glTF file and splits its meshes into clusters.
  static Future<Node> load(BakeCache cache) async {
    final data = await rootBundle.load(_model);
    final ship = await Node.fromGlbAsset(_model);
    ship.localTransform = _place * ship.localTransform;
    var count = 0;
    Future<void> convert(Node node) async {
      node.shadowStatic = true;
      for (final primitive in node.mesh?.primitives ?? <MeshPrimitive>[]) {
        final mesh = primitive.geometry.extractMeshData();
        primitive.geometry = await cache.geometry(
          'ship_${count++}',
          sources: [data],
          bake: () => VirtualGeometry.bake(
            positions: mesh.positions,
            normals: mesh.normals,
            texCoords: mesh.texCoords,
            indices: mesh.indices!,
            fallbackError: 0.02,
          ),
        );
      }
      for (final child in node.children) {
        await convert(child);
      }
    }

    await convert(ship);
    return ship;
  }
}
