import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import '../rendering/colors.dart';
import 'leaf_mask.dart';
import 'species.dart';

/// The materials of everything that grows, and of the stones.
class PlantMaterials {
  PlantMaterials._(this.leaves, this.grass, this.coverings);

  final PhysicallyBasedMaterial leaves;
  final PhysicallyBasedMaterial grass;
  final Map<Covering, PhysicallyBasedMaterial> coverings;

  static final Vector2 _wind = Vector2(0.94, 0.34);

  /// [bindGround] gives a material the ground to blend into.
  static Future<PlantMaterials> load(
    void Function(MaterialParameters) bindGround,
  ) async {
    final leaves = PhysicallyBasedMaterial()
      ..alphaMode = AlphaMode.mask
      ..baseColorTexture = LeafMask.texture
      ..doubleSided = true
      ..metallicFactor = 0
      ..roughnessFactor = 0.5
      ..virtualGeometryMaterial = await _leaves(0.5, tint: 1.9);
    final grass = PhysicallyBasedMaterial()
      ..doubleSided = true
      ..metallicFactor = 0
      ..roughnessFactor = 0.6
      ..virtualGeometryMaterial = await _leaves(0.6);
    return PlantMaterials._(leaves, grass, {
      for (final covering in Covering.values)
        covering: await _covering(covering, bindGround),
    })..hasWind = true;
  }

  /// Whether the plants move.
  set hasWind(bool value) {
    // The wood and the leaves alike, so that they stay together.
    final trees = value
        ? SurfaceSway(
            strength: 0.3,
            startHeight: 1,
            height: 9,
            direction: _wind,
          )
        : null;
    leaves.sway = trees;
    for (final MapEntry(key: covering, value: material) in coverings.entries) {
      if (!covering.isStone) material.sway = trees;
    }
    grass.sway = value
        ? SurfaceSway(
            strength: 0.05,
            height: 0.25,
            direction: _wind,
            speed: 2,
            gustLength: 9,
          )
        : null;
  }

  static Future<FmatMaterial> _leaves(
    double roughness, {
    double tint = 1,
  }) async {
    final material = await loadFmatMaterial('assets/materials/leaves.fmat');
    material.parameters
      ..setFloat('roughness', roughness)
      ..setVec3('tint', Vector3(tint, tint, 0.8 * tint));
    return material;
  }

  static Future<PhysicallyBasedMaterial> _covering(
    Covering covering,
    void Function(MaterialParameters) bindGround,
  ) async {
    final path = 'assets/textures/${covering.texture}';
    final (texture, normal, clusters) = await (
      Texture2D.fromAsset('${path}_color.jpg'),
      Texture2D.fromAsset('${path}_normal.jpg', content: TextureContent.normal),
      loadFmatMaterial('assets/materials/grounded.fmat'),
    ).wait;
    final color = linearColor(covering.color);
    final (r, g, b) = covering.textureMean;
    clusters.parameters
      ..setTextureSource('tile_color', texture)
      ..setTextureSource('tile_normal', normal)
      ..setVec3('tint', Vector3(color.r / r, color.g / g, color.b / b))
      ..setFloat('tiles_per_metre', covering.tilesPerMetre)
      ..setFloat('blend_height', covering.isStone ? 0.3 : 0.2);
    bindGround(clusters.parameters);
    return PhysicallyBasedMaterial()
      ..baseColorFactor = Vector4(color.r, color.g, color.b, 1)
      ..metallicFactor = 0
      ..roughnessFactor = 0.9
      ..virtualGeometryMaterial = clusters;
  }
}
