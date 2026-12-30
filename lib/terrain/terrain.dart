import 'dart:typed_data';

import 'package:flutter_scene/gpu.dart' as gpu;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import '../island/island_map.dart';
import '../plants/plant_model.dart';
import '../rendering/bake_cache.dart';
import 'ground_grid.dart';
import 'ground_texture.dart';
import 'sand_relief.dart';

/// What the ground shows of its virtual texture.
enum GroundView { shaded, levels, missingPages }

/// The ground of the islands.
class Terrain {
  Terrain._(this.node, this._texture, this._heights, this._parameters);

  final Node node;
  final GroundTexture _texture;
  final Texture2D _heights;

  // Those of the clusters and of the ordinary mesh.
  final List<MaterialParameters> _parameters;

  bool get isSettled => _texture.isSettled;

  static Future<Terrain> load(
    IslandMap map,
    GroundGrid grid,
    ({TriangleMesh bare, TriangleMesh grassy}) meshes,
    Float32List sandRelief,
    BakeCache cache,
    gpu.ShaderLibrary shaders,
  ) async {
    final (texture, clusters, ordinary) = await (
      GroundTexture.load(map, sandRelief, shaders['GroundBakeFragment']!),
      loadFmatMaterial('assets/materials/ground_clusters.fmat'),
      loadFmatMaterial('assets/materials/ground_mesh.fmat'),
    ).wait;
    final parameters = [clusters.parameters, ordinary.parameters];
    for (final each in parameters) {
      texture.bind(each);
      each.setFloat('relief', GroundTexture.relief);
    }
    Future<VirtualGeometry> bake(String name, TriangleMesh mesh) =>
        cache.geometry(
          name,
          sources: mesh.arrays,
          bake: () => VirtualGeometry.bake(
            positions: mesh.positions,
            normals: mesh.normals,
            texCoords: mesh.texCoords,
            indices: mesh.indices,
            fallbackError: 0.1,
          ),
        );
    final (bare, grassy) = await (
      bake('ground', meshes.bare),
      bake('ground_grassy', meshes.grassy),
    ).wait;
    bare.displacement = SandRelief.displacement(sandRelief);
    // Sand, for the light that bounces off it.
    final material = PhysicallyBasedMaterial()
      ..baseColorFactor = Vector4(0.42, 0.38, 0.27, 1)
      ..metallicFactor = 0
      ..roughnessFactor = 0.95
      ..virtualGeometryMaterial = clusters;
    ordinary.globalIlluminationColor = Vector3(0.42, 0.38, 0.27);
    final node = Node(name: 'Ground');
    for (final geometry in [bare, grassy]) {
      node.add(Node(mesh: Mesh(geometry, material))..shadowStatic = true);
    }
    return Terrain._(node, texture, grid.texture(), parameters)
      .._ripples = bare.displacement
      .._geometries = [bare, grassy]
      .._clusters = material
      .._ordinary = ordinary;
  }

  /// The bare ground, and that under the grass.
  late final List<VirtualGeometry> _geometries;
  late final Material _clusters;
  late final Material _ordinary;

  late final SurfaceDisplacement? _ripples;

  /// Whether the sand has a shape up close, or only looks as if it had.
  set hasRipples(bool value) =>
      _geometries.first.displacement = value ? _ripples : null;

  /// Draws clusters, or the simplified mesh with a material of its own.
  set usesVirtualGeometry(bool value) {
    if (value == _usesVirtualGeometry) return;
    _usesVirtualGeometry = value;
    for (final (i, geometry) in _geometries.indexed) {
      node.children[i].mesh = Mesh(geometry, value ? _clusters : _ordinary);
    }
  }

  bool _usesVirtualGeometry = true;

  /// Lets a material of `assets/materials/grounded.fmat` take on the color of
  /// the ground where it meets it.
  void bindBlend(MaterialParameters parameters) {
    _texture.bind(parameters, withNormal: false);
    parameters
      ..setTextureSource('ground_heights', _heights)
      ..setVec4('ground_heights_area', GroundGrid.area);
  }

  set view(GroundView value) {
    for (final parameters in _parameters) {
      parameters.setFloat('show_pages', value.index.toDouble());
    }
  }

  /// Moves the wash on the beach along. [seconds] is the clock of the sea.
  void update(double seconds) {
    for (final parameters in _parameters) {
      parameters.setVec2('shore', Vector2(seconds, 0.35));
    }
  }

  void dispose() => _texture.dispose();
}
