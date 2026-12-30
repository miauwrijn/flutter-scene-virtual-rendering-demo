import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import '../rendering/bake_cache.dart';
import 'grass_patch.dart';
import 'leaf_mask.dart';
import 'placement.dart';
import 'plain_plants.dart';
import 'plant_group.dart';
import 'plant_materials.dart';
import 'plant_model.dart';
import 'species.dart';
import 'strap_leaves.dart';

/// Everything that grows on the islands and the stones between, as instances of
/// virtual geometry. Each kind appears once it is baked.
class PlantField {
  PlantField(this._placement, this._materials, this._cache);

  final Placement _placement;
  final PlantMaterials _materials;
  final BakeCache _cache;

  final Node node = Node(name: 'Plants');

  late final Map<PlantGroup, Node> _groups = {
    for (final group in PlantGroup.values) group: _addGroup(group),
  };

  Node _addGroup(PlantGroup group) {
    final added = Node(name: group.name);
    node.add(added);
    return added;
  }

  final PlainPlants _plain = PlainPlants();

  /// Whether virtual geometry draws the plants, or else ordinary meshes.
  set usesVirtualGeometry(bool value) => _plain.isShown = !value;

  void update(Vector3 eye) => _plain.update(eye);

  void show(PlantGroup group, bool isShown) =>
      _groups[group]!.visible = isShown;

  /// The triangles of all instances at full detail.
  int sourceTriangles = 0;
  int instances = 0;

  /// The most triangles of a crown where clusters are not drawn.
  static const int _simpleCrown = 2500;

  /// How much of a merged needle's error counts. The twigs of a crown hide each
  /// other's, and a pine has millions of needles.
  static const double _twigError = 0.25;

  /// The share of its face below which a voxel of a crown merges into the one
  /// beside it. Needles leave many almost empty, and each one costs time.
  static const double _fullVoxel = 0.2;

  /// Bakes every kind, or reads it from disk. [onProgress] is told how many of
  /// how many are done.
  Future<void> grow(void Function(int done, int total) onProgress) async {
    final models = _models();
    final jobs = <Future<void> Function()>[
      for (final density in Placement.patchDensities.indexed)
        () => _growGrass(density.$1, density.$2),
      _placeBoulders,
      for (final MapEntry(key: species, value: transforms) in models.entries)
        () => _growSpecies(species, transforms),
    ];
    var done = 0;
    onProgress(0, jobs.length);
    Future<void> run(Future<void> Function() job) async {
      await job();
      onProgress(++done, jobs.length);
    }

    if (kIsWeb) {
      // One at a time, as a bake holds up the frames.
      for (final job in jobs) {
        await run(job);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    } else {
      await jobs.map(run).wait;
    }
  }

  /// The species to bake with their transforms. In the browser similar ones
  /// share a model, as nothing is kept there and bakes run on the page's own
  /// thread.
  Map<Species, List<Float32List>> _models() {
    final models = <Species, List<Float32List>>{};
    for (final MapEntry(key: species, value: transforms)
        in _placement.plants.entries) {
      if (transforms.isEmpty) continue;
      final model = kIsWeb ? species.webStandIn : species;
      models.putIfAbsent(model, () => []).add(transforms);
    }
    return models;
  }

  Future<void> _growSpecies(
    Species species,
    List<Float32List> transforms,
  ) async {
    final model = await _load(species.model);
    final (wood, crown) = (model.wood, model.crown);
    // Together, or trees stand without their leaves for a while.
    final (woodGeometry, crownGeometry) = await (
      wood == null
          ? Future<VirtualGeometry?>.value()
          : _bakeWood(species.model, wood),
      crown == null
          ? Future<VirtualGeometry?>.value()
          : _bakeCrown(species, model.bytes, crown),
    ).wait;
    final group = PlantGroup.of(species.covering);
    if (woodGeometry != null) {
      _add(
        group,
        woodGeometry,
        _materials.coverings[species.covering]!,
        transforms,
        mesh: wood!,
      );
    }
    if (crownGeometry != null) {
      _add(
        group,
        crownGeometry,
        species.hasStraps ? _materials.fronds : _materials.leaves,
        transforms,
        mesh: species.hasStraps
            ? crown!.twig.withTexCoords(StrapLeaves.texCoords(crown))
            : crown!.twig,
        crown: crown,
      );
    }
  }

  Future<void> _growGrass(int index, double density) async {
    final transforms = _placement.grass[index];
    if (transforms.isEmpty) return;
    // The simplified meshes that a browser draws have no draw distance.
    const layers = kIsWeb
        ? [(share: 1.0, from: 0.0, to: 0.0)]
        : GrassPatch.layers;
    await [
      for (final (i, layer) in layers.indexed)
        _growGrassLayer(
          'grass_${index}_$i',
          density * layer.share,
          math.max(8, (60 * layer.share).round()),
          transforms,
          seed: index + 1 + i * Placement.patchDensities.length,
          from: layer.from,
          to: layer.to,
        ),
    ].wait;
  }

  Future<void> _growGrassLayer(
    String name,
    double density,
    int fallbackTriangles,
    Float32List transforms, {
    required int seed,
    required double from,
    required double to,
  }) async {
    final patch = GrassPatch.build(
      size: Placement.patchSize,
      density: density,
      seed: seed,
    );
    final geometry = await _cache.geometry(
      name,
      sources: patch.arrays,
      bake: () => VirtualGeometry.bakeFoliage(
        positions: patch.positions,
        normals: patch.normals,
        colors: patch.colors,
        indices: patch.indices,
        fallbackTriangles: fallbackTriangles,
      ),
    );
    final random = math.Random(seed);
    _add(
      PlantGroup.grass,
      geometry,
      _materials.grass,
      [transforms],
      mesh: patch,
      drawDistance: () => from + (to - from) * random.nextDouble(),
    );
  }

  Future<void> _placeBoulders() async {
    final boulder = (await _load('granite_boulder')).wood!;
    final center = boulder.bounds.center..y = 0;
    final mesh = boulder.translated(-center);
    final geometry = await _bakeWood('granite_boulder', mesh);
    _add(PlantGroup.stones, geometry, _materials.coverings[Covering.granite]!, [
      _placement.boulders,
    ], mesh: mesh);
  }

  static Future<PlantModel> _load(String name) async {
    final data = await rootBundle.load('assets/plants/$name.plant');
    return PlantModel.parse(Uint8List.sublistView(data));
  }

  Future<VirtualGeometry> _bakeWood(String name, TriangleMesh mesh) =>
      _cache.geometry(
        '${name}_wood',
        sources: mesh.arrays,
        bake: () => VirtualGeometry.bake(
          positions: mesh.positions,
          normals: mesh.normals,
          texCoords: mesh.texCoords,
          colors: mesh.colors,
          indices: mesh.indices,
          fallbackError: 0.05,
        ),
      );

  Future<VirtualGeometry> _bakeCrown(
    Species species,
    Uint8List source,
    Crown crown,
  ) {
    final twig = crown.twig;
    final texCoords = species.hasStraps
        ? StrapLeaves.texCoords(crown)
        : twig.texCoords;
    final triangles = twig.triangleCount * crown.placements.length;
    final voxelsPerTriangle = math.min(0.25, 120000 / triangles);
    return _cache.geometry(
      '${species.model}_crown',
      sources: [
        source,
        if (species.hasStraps) texCoords!,
        Float64List.fromList([
          voxelsPerTriangle,
          _simpleCrown.toDouble(),
          _twigError,
          _fullVoxel,
        ]),
      ],
      mask: LeafMask.mask,
      bake: () => VirtualGeometry.bakeFoliage(
        positions: twig.positions,
        normals: twig.normals,
        texCoords: texCoords,
        colors: twig.colors,
        indices: twig.indices,
        leafOfTriangle: crown.leafOfTriangle,
        stemOfTriangle: crown.stemOfTriangle,
        placements: crown.placements,
        placementShades: crown.shades,
        exposureOfTriangle: Float32List.fromList([
          for (final exposure in crown.exposure)
            for (var i = 0; i < twig.triangleCount; i++) exposure,
        ]),
        mask: LeafMask.mask,
        fallbackTriangles: _simpleCrown,
        options: FoliageOptions(
          voxelsPerTriangle: voxelsPerTriangle,
          partErrorScale: _twigError,
          minVoxelCoverage: _fullVoxel,
        ),
      ),
    );
  }

  void _add(
    PlantGroup group,
    VirtualGeometry geometry,
    Material material,
    List<Float32List> transforms, {
    required TriangleMesh mesh,
    Crown? crown,
    double Function()? drawDistance,
  }) {
    final plants = InstancedMesh(geometry: geometry, material: material);
    for (final list in transforms) {
      for (var i = 0; i < list.length; i += 16) {
        plants.addInstance(
          Matrix4.fromList(list.sublist(i, i + 16)),
          drawDistance: drawDistance?.call() ?? 0,
        );
      }
    }
    sourceTriangles += geometry.sourceTriangleCount * plants.instanceCount;
    instances += plants.instanceCount;
    final added = Node()
      ..addComponent(InstancedMeshComponent(plants))
      ..shadowStatic = true;
    if (drawDistance != null) {
      // Its shadow is the darkening of the blades toward the ground, and a
      // million blades would only slow the traced light down.
      added
        ..shadowCastingMode = ShadowCastingMode.off
        ..contributesToGlobalIllumination = false;
    }
    final parent = _groups[group]!..add(added);
    _plain.add(
      parent: parent,
      node: added,
      simplified: plants,
      mesh: mesh,
      material: _materials.plainOf(material),
      crown: crown,
    );
  }
}
