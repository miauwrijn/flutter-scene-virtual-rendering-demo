import 'package:flutter_scene/gpu.dart' as gpu;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import '../island/island_map.dart';
import 'sea_material.dart';
import 'sea_mesh.dart';

/// The sea, to the horizon.
class Sea {
  Sea._(this.node, this._parameters);

  final Node node;
  final MaterialParameters _parameters;

  static Future<Sea> load(IslandMap map, gpu.ShaderLibrary shaders) async {
    final material = await SeaMaterial.load(shaders);
    material.parameters
      ..setTextureSource(
        'floor_heights',
        Texture2D.fromData(
          map.heights,
          IslandMap.size,
          IslandMap.size,
          format: DataTextureFormat.r32Float,
        ),
      )
      ..setVec4(
        'floor_area',
        Vector4(
          IslandMap.originX,
          IslandMap.originZ,
          IslandMap.extent,
          IslandMap.seaDepth,
        ),
      );
    final node = Node(name: 'Sea', mesh: Mesh(SeaMesh.build(), material))
      ..frustumCulled = false
      ..shadowCastingMode = ShadowCastingMode.off
      ..contributesToGlobalIllumination = false;
    return Sea._(node, material.parameters);
  }

  /// Moves the waves to [seconds] and the mesh under [eye].
  void update(double seconds, Vector3 eye, {required double daylight}) {
    _parameters
      ..setFloat('time', seconds)
      ..setFloat('daylight', daylight);
    node.localTransform = Matrix4.translationValues(
      SeaMesh.snap(eye.x),
      0,
      SeaMesh.snap(eye.z),
    );
  }
}
