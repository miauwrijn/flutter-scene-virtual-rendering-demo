import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import '../rendering/colors.dart';
import 'leaf_mask.dart';
import 'species.dart';

/// The kinds of leaves that shaders/plants/leaf_blade.glsl draws.
enum LeafBlade { plain, broad, strap }

/// The materials of everything that grows, and of the stones.
class PlantMaterials {
  PlantMaterials._(this.leaves, this.fronds, this.grass, this.coverings);

  final PhysicallyBasedMaterial leaves;

  /// The leaves of palms.
  final PhysicallyBasedMaterial fronds;
  final PhysicallyBasedMaterial grass;
  final Map<Covering, PhysicallyBasedMaterial> coverings;

  /// The leaves on ordinary meshes, in the color that leaves.fmat gives them.
  late final PhysicallyBasedMaterial _plainLeaves = _plainCrown();

  /// What an ordinary mesh wears for [material].
  Material plainOf(Material material) =>
      material == leaves || material == fronds ? _plainLeaves : material;

  static const double _crownTint = 1.9;

  static final Vector2 _wind = Vector2(0.94, 0.34);

  /// [bindGround] gives a material the ground to blend into.
  static Future<PlantMaterials> load(
    void Function(MaterialParameters) bindGround,
  ) async {
    final leaves = await _crown(LeafBlade.broad);
    final fronds = await _crown(LeafBlade.strap);
    final grass = PhysicallyBasedMaterial()
      ..doubleSided = true
      ..metallicFactor = 0
      ..roughnessFactor = 0.6
      ..virtualGeometryMaterial = await _leaves(0.6, LeafBlade.plain);
    return PlantMaterials._(leaves, fronds, grass, {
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
    fronds.sway = trees;
    _plainLeaves.sway = trees;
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
    for (final MapEntry(key: covering, value: material) in coverings.entries) {
      if (!covering.isStone) _bindSway(material, trees);
    }
  }

  double _seconds = 0;

  /// Moves the bark along with the wind, [delta] seconds on.
  void update(double delta) {
    _seconds += delta;
    for (final MapEntry(key: covering, value: material) in coverings.entries) {
      if (covering.isStone) continue;
      _parametersOf(material).setFloat('sway_time', _seconds);
    }
  }

  static MaterialParameters _parametersOf(PhysicallyBasedMaterial material) =>
      material.virtualGeometryMaterial!.parameters;

  /// Gives a material of grounded.fmat the wind that the engine sways it by.
  static void _bindSway(PhysicallyBasedMaterial material, SurfaceSway? sway) {
    final wind = (sway?.direction ?? Vector2.zero()).normalized();
    _parametersOf(material)
      ..setVec4(
        'sway_shape',
        Vector4(
          sway?.strength ?? 0,
          sway?.startHeight ?? 0,
          sway?.height ?? 1,
          sway?.turbulence ?? 0,
        ),
      )
      ..setVec4(
        'sway_wind',
        Vector4(
          wind.x,
          wind.y,
          sway?.speed ?? 0,
          2 * math.pi / (sway?.gustLength ?? 1),
        ),
      );
  }

  static Future<PhysicallyBasedMaterial> _crown(LeafBlade blade) async =>
      _cutLeaves()
        ..virtualGeometryMaterial = await _leaves(0.5, blade, tint: _crownTint);

  static PhysicallyBasedMaterial _plainCrown() => _cutLeaves()
    ..baseColorFactor = Vector4(_crownTint, _crownTint, 0.8 * _crownTint, 1);

  static PhysicallyBasedMaterial _cutLeaves() => PhysicallyBasedMaterial()
    ..alphaMode = AlphaMode.mask
    ..baseColorTexture = LeafMask.texture
    ..doubleSided = true
    ..metallicFactor = 0
    ..roughnessFactor = 0.5;

  static Future<FmatMaterial> _leaves(
    double roughness,
    LeafBlade blade, {
    double tint = 1,
  }) async {
    final material = await loadFmatMaterial('assets/materials/leaves.fmat');
    material.parameters
      ..setFloat('roughness', roughness)
      ..setFloat('blade', blade.index.toDouble())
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
