import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import 'plant_model.dart';

/// The plants as ordinary meshes, to compare virtual geometry with.
///
/// The nearest have every triangle that the clusters are made of. All of them
/// would be over ten billion a frame, so past [budget] crowns have fewer and
/// larger leaves.
class PlainPlants {
  /// The most triangles to give the nearest plants.
  static const int budget = kIsWeb ? 10000000 : 60000000;

  /// How far the eye moves before the nearest are picked again (m).
  static const double _step = 8;

  final List<_Kind> _kinds = [];
  bool _isShown = false;
  Vector3? _pickedAt;

  /// Adds what [node] draws with virtual geometry. Its plain meshes stand
  /// beside it, in [parent].
  void add({
    required Node parent,
    required Node node,
    required InstancedMesh simplified,
    required TriangleMesh mesh,
    required Material material,
    Crown? crown,
  }) {
    final kind = _Kind(node, simplified, mesh, material, crown);
    parent
      ..add(kind.near)
      ..add(kind.far)
      ..add(kind.shadows);
    _kinds.add(kind);
    if (_isShown) {
      kind.isShown = true;
      _pickedAt = null;
    }
  }

  set isShown(bool value) {
    if (value == _isShown) return;
    _isShown = value;
    _pickedAt = null;
    for (final kind in _kinds) {
      kind.isShown = value;
    }
  }

  /// Picks the plants nearest to [eye].
  void update(Vector3 eye) {
    if (!_isShown) return;
    final before = _pickedAt;
    if (before != null && before.distanceTo(eye) < _step) return;
    _pickedAt = eye.clone();
    final all = <({double distance, _Kind kind, int index})>[
      for (final kind in _kinds)
        for (var i = 0; i < kind.simplified.instanceCount; i++)
          (distance: kind.distanceTo(eye, i), kind: kind, index: i),
    ]..sort((a, b) => a.distance.compareTo(b.distance));
    final picked = {for (final kind in _kinds) kind: <int>{}};
    var triangles = 0;
    for (final (:distance, :kind, :index) in all) {
      // Its instances past their draw distance cost nothing.
      final drawn = kind.simplified.instanceDrawDistanceAt(index);
      if (drawn > 0 && distance > drawn + _step) continue;
      triangles += kind.triangles;
      if (triangles > budget) break;
      picked[kind]!.add(index);
    }
    for (final MapEntry(key: kind, value: near) in picked.entries) {
      if (kind.isBuilt) {
        kind.split(near);
      } else {
        unawaited(kind.build().then((_) => _pickedAt = null));
      }
    }
  }
}

class _Kind {
  _Kind(this._virtual, this.simplified, this._mesh, this._material, this._crown)
    : triangles = _mesh.triangleCount * (_crown?.placements.length ?? 1);

  /// Crowns with more are drawn twig by twig, as one mesh of a pine would take
  /// most of a gigabyte. Its twigs keep still in the wind.
  static const int _mostInOneMesh = 1000000;

  /// The triangles of a far crown.
  static const int _fewest = 6000;

  final Node _virtual;
  final InstancedMesh simplified;
  final TriangleMesh _mesh;
  final Material _material;
  final Crown? _crown;
  final int triangles;

  final Node near = _node(), far = _node();

  /// All of them as from afar, for their shadows and the light they bounce.
  final Node shadows = Node()..visible = false;

  static Node _node() => Node()
    ..visible = false
    ..shadowCastingMode = ShadowCastingMode.off
    ..contributesToGlobalIllumination = false;

  bool get _isByTwig => triangles > _mostInOneMesh;

  InstancedMesh? _full, _distant;
  Future<void>? _building;
  bool _isShown = false;

  bool get _castsShadow => _virtual.shadowCastingMode != ShadowCastingMode.off;

  bool get isBuilt => _full != null;

  set isShown(bool value) {
    _isShown = value;
    // Until its meshes are there, the virtual geometry draws its own stand-in.
    _virtual.visible = !value || !isBuilt;
    shadows.visible = value && isBuilt && _castsShadow;
    if (!value) near.visible = far.visible = false;
  }

  double distanceTo(Vector3 eye, int index) =>
      simplified.instanceTransformAt(index).getTranslation().distanceTo(eye);

  Future<void> build() => _building ??= _build();

  Future<void> _build() async {
    final crown = _crown;
    final mesh = crown == null || _isByTwig
        ? _mesh
        : await compute(_merge, (_mesh, crown.placements, crown.shades));
    final Geometry distant = crown != null && triangles > 2 * _fewest
        ? _geometry(await compute(_thin, (_mesh, crown)))
        : simplified.geometry;
    final all = InstancedMesh(geometry: distant, material: _material);
    for (var i = 0; i < simplified.instanceCount; i++) {
      all.addInstance(simplified.instanceTransformAt(i));
    }
    shadows
      ..shadowCastingMode = ShadowCastingMode.shadowsOnly
      ..shadowStatic = true
      ..contributesToGlobalIllumination =
          _virtual.contributesToGlobalIllumination
      ..addComponent(InstancedMeshComponent(all));
    final far = _distant = InstancedMesh(
      geometry: distant,
      material: _material,
    );
    final full = InstancedMesh(geometry: _geometry(mesh), material: _material);
    this.far.addComponent(InstancedMeshComponent(far));
    near.addComponent(InstancedMeshComponent(full));
    _full = full;
    isShown = _isShown;
  }

  static MeshGeometry _geometry(TriangleMesh mesh) => MeshGeometry.fromArrays(
    positions: mesh.positions,
    normals: mesh.normals,
    texCoords: mesh.texCoords,
    colors: mesh.colors,
    indices: mesh.indices,
    retainCpuData: false,
  );

  /// Draws the plants of [picked] in full and the others simplified.
  void split(Set<int> picked) {
    final whole = <Matrix4>[], rest = <Matrix4>[];
    final wholeTo = <double>[], restTo = <double>[];
    for (var i = 0; i < simplified.instanceCount; i++) {
      final isNear = picked.contains(i);
      (isNear ? whole : rest).add(simplified.instanceTransformAt(i));
      (isNear ? wholeTo : restTo).add(simplified.instanceDrawDistanceAt(i));
    }
    _fill(_distant!, far, _pack(rest), restTo);
    final full = _full!;
    final crown = _crown;
    if (crown == null || !_isByTwig) {
      _fill(full, near, _pack(whole), wholeTo);
      return;
    }
    final twigs = [
      for (final tree in whole)
        for (final placement in crown.placements) tree * placement as Matrix4,
    ];
    final shades = Float32List(twigs.length * 4);
    for (var i = 0; i < twigs.length; i++) {
      final shade = crown.shades[i % crown.placements.length];
      shades
        ..fillRange(i * 4, i * 4 + 3, shade)
        ..[i * 4 + 3] = 1;
    }
    _fill(full, near, _pack(twigs), null, shades);
  }

  static void _fill(
    InstancedMesh mesh,
    Node node,
    Float32List transforms,
    List<double>? drawDistances, [
    Float32List? colors,
  ]) {
    mesh.clearInstances();
    node.visible = transforms.isNotEmpty;
    if (transforms.isEmpty) return;
    mesh.addInstances(transforms, colors: colors, drawDistances: drawDistances);
  }

  static Float32List _pack(List<Matrix4> matrices) {
    final packed = Float32List(matrices.length * 16);
    for (final (i, matrix) in matrices.indexed) {
      packed.setAll(i * 16, matrix.storage);
    }
    return packed;
  }

  /// A crown with about [_fewest] triangles: some of its leaves, larger to cover
  /// as much as all did.
  static TriangleMesh _thin((TriangleMesh, Crown) plant) {
    final (twig, crown) = plant;
    final leaves = <int, List<int>>{};
    for (var i = 0; i < twig.triangleCount; i++) {
      if (crown.stemOfTriangle[i]) continue;
      (leaves[crown.leafOfTriangle[i]] ??= []).add(i);
    }
    final kinds = leaves.values.toList();
    final perLeaf = twig.triangleCount / kinds.length;
    final all = kinds.length * crown.placements.length;
    final kept = math.min(all, (_fewest / perLeaf).ceil());
    final size = math.sqrt(all / kept);
    final random = math.Random(1);
    final positions = <double>[], normals = <double>[], colors = <double>[];
    final texCoords = <double>[], indices = <int>[];
    for (var i = 0; i < kept; i++) {
      final leaf = ((i + random.nextDouble()) * all / kept).floor();
      final at = leaf ~/ kinds.length;
      final placement = crown.placements[at];
      final corners = [
        for (final triangle in kinds[leaf % kinds.length])
          for (var k = 0; k < 3; k++) twig.indices[triangle * 3 + k],
      ];
      Vector3 read(Float32List from, int v) =>
          Vector3(from[v * 3], from[v * 3 + 1], from[v * 3 + 2]);
      final middle = Vector3.zero();
      for (final v in corners) {
        middle.add(read(twig.positions, v));
      }
      middle.scale(1 / corners.length);
      final placed = <int, int>{};
      for (final v in corners) {
        indices.add(
          placed.putIfAbsent(v, () {
            final p = middle + (read(twig.positions, v) - middle) * size;
            positions.addAll(placement.transformed3(p).storage);
            normals.addAll(
              (placement.rotated3(read(twig.normals, v))..normalize()).storage,
            );
            texCoords.addAll([
              twig.texCoords?[v * 2] ?? 0.5,
              twig.texCoords?[v * 2 + 1] ?? 0.5,
            ]);
            colors.addAll([
              for (var k = 0; k < 3; k++)
                (twig.colors?[v * 4 + k] ?? 1) * crown.shades[at],
              1,
            ]);
            return positions.length ~/ 3 - 1;
          }),
        );
      }
    }
    return TriangleMesh(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      texCoords: Float32List.fromList(texCoords),
      colors: Float32List.fromList(colors),
      indices: Uint32List.fromList(indices),
    );
  }

  /// A crown as one mesh.
  static TriangleMesh _merge((TriangleMesh, List<Matrix4>, Float32List) crown) {
    final (twig, placements, shades) = crown;
    final vertices = twig.positions.length ~/ 3;
    final total = vertices * placements.length;
    final positions = Float32List(total * 3), normals = Float32List(total * 3);
    final colors = Float32List(total * 4);
    final texCoords = twig.texCoords == null ? null : Float32List(total * 2);
    final indices = Uint32List(twig.indices.length * placements.length);
    for (final (i, placement) in placements.indexed) {
      final m = placement.storage, first = i * vertices;
      for (var v = 0; v < vertices; v++) {
        final at = v * 3, to = (first + v) * 3;
        final (x, y, z) = (
          twig.positions[at],
          twig.positions[at + 1],
          twig.positions[at + 2],
        );
        final (nx, ny, nz) = (
          twig.normals[at],
          twig.normals[at + 1],
          twig.normals[at + 2],
        );
        var length = 0.0;
        for (var k = 0; k < 3; k++) {
          positions[to + k] =
              m[k] * x + m[4 + k] * y + m[8 + k] * z + m[12 + k];
          // A twig is as large along each axis, so its normals only turn.
          final n = m[k] * nx + m[4 + k] * ny + m[8 + k] * nz;
          normals[to + k] = n;
          length += n * n;
        }
        length = math.sqrt(math.max(length, 1e-12));
        for (var k = 0; k < 3; k++) {
          normals[to + k] /= length;
          colors[(first + v) * 4 + k] =
              (twig.colors?[v * 4 + k] ?? 1) * shades[i];
        }
        colors[(first + v) * 4 + 3] = 1;
      }
      texCoords?.setAll(first * 2, twig.texCoords!);
      final start = i * twig.indices.length;
      for (var k = 0; k < twig.indices.length; k++) {
        indices[start + k] = twig.indices[k] + first;
      }
    }
    return TriangleMesh(
      positions: positions,
      normals: normals,
      texCoords: texCoords,
      colors: colors,
      indices: indices,
    );
  }
}
