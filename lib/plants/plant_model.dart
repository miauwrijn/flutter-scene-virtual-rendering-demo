import 'dart:convert';
import 'dart:typed_data';

import 'package:vector_math/vector_math.dart';

/// Triangles as arrays, as `VirtualGeometry.bake` takes them.
class TriangleMesh {
  const TriangleMesh({
    required this.positions,
    required this.normals,
    required this.indices,
    this.texCoords,
    this.colors,
  });

  final Float32List positions;
  final Float32List normals;
  final Uint32List indices;
  final Float32List? texCoords;
  final Float32List? colors;

  int get triangleCount => indices.length ~/ 3;

  /// Every array, which is what a bake of this mesh depends on.
  List<TypedData> get arrays => [
    positions,
    normals,
    indices,
    ?texCoords,
    ?colors,
  ];

  TriangleMesh withTexCoords(Float32List texCoords) => TriangleMesh(
    positions: positions,
    normals: normals,
    indices: indices,
    texCoords: texCoords,
    colors: colors,
  );

  /// The mesh moved by [offset].
  TriangleMesh translated(Vector3 offset) {
    final moved = Float32List.fromList(positions);
    for (var i = 0; i < moved.length; i += 3) {
      moved[i] += offset.x;
      moved[i + 1] += offset.y;
      moved[i + 2] += offset.z;
    }
    return TriangleMesh(
      positions: moved,
      normals: normals,
      indices: indices,
      texCoords: texCoords,
      colors: colors,
    );
  }

  Aabb3 get bounds {
    final box = Aabb3.minMax(
      Vector3.all(double.infinity),
      Vector3.all(double.negativeInfinity),
    );
    for (var i = 0; i < positions.length; i += 3) {
      box.hullPoint(Vector3(positions[i], positions[i + 1], positions[i + 2]));
    }
    return box;
  }
}

/// A plant's leaves: one twig, and where it stands in the crown.
class Crown {
  const Crown({
    required this.twig,
    required this.leafOfTriangle,
    required this.stemOfTriangle,
    required this.placements,
    required this.shades,
    required this.exposure,
  });

  final TriangleMesh twig;
  final Uint32List leafOfTriangle;
  final List<bool> stemOfTriangle;
  final List<Matrix4> placements;

  /// How light each placement is, darker inside the crown.
  final Float32List shades;

  /// How much of each placement can be seen from outside, from 0 to 1.
  final Float32List exposure;
}

/// A plant or stone as it is baked: its wood, its leaves or both.
///
/// A file starts with the length of a JSON list of arrays, each with its name,
/// type, place and length. The arrays follow at the next multiple of four bytes.
class PlantModel {
  PlantModel._(this.bytes, this.wood, this.crown);

  /// The file.
  final Uint8List bytes;
  final TriangleMesh? wood;
  final Crown? crown;

  factory PlantModel.parse(Uint8List bytes) {
    final headerLength = ByteData.sublistView(
      bytes,
    ).getUint32(0, Endian.little);
    final header = jsonDecode(utf8.decode(bytes.sublist(4, 4 + headerLength)));
    final start = (4 + headerLength + 3) & ~3;
    // Copied, as typed lists need an aligned start.
    final body = bytes.sublist(start).buffer;
    final arrays = <String, List<num>>{
      for (final {
            'name': String name,
            'type': String type,
            'offset': int offset,
            'length': int length,
          }
          in header as List)
        name: switch (type) {
          'f32' => body.asFloat32List(offset, length),
          'u32' => body.asUint32List(offset, length),
          'u16' => body.asUint16List(offset, length),
          'u8' => body.asUint8List(offset, length),
          _ => throw FormatException('Unknown type of array', type),
        },
    };
    return PlantModel._(
      bytes,
      _mesh(arrays, 'wood'),
      arrays.containsKey('crown.placements') ? _crown(arrays) : null,
    );
  }

  static TriangleMesh? _mesh(Map<String, List<num>> arrays, String name) {
    final positions = arrays['$name.positions'];
    if (positions == null) return null;
    return TriangleMesh(
      positions: positions as Float32List,
      normals: arrays['$name.normals']! as Float32List,
      indices: _uint32(arrays['$name.indices']!),
      texCoords: arrays['$name.texCoords'] as Float32List?,
      colors: arrays['$name.colors'] as Float32List?,
    );
  }

  static Crown _crown(Map<String, List<num>> arrays) {
    final rows = arrays['crown.placements']!;
    return Crown(
      twig: _mesh(arrays, 'twig')!,
      leafOfTriangle: _uint32(arrays['twig.leafOfTriangle']!),
      stemOfTriangle: [
        for (final isStem in arrays['twig.stemOfTriangle']!) isStem != 0,
      ],
      placements: [
        for (var i = 0; i < rows.length; i += 12)
          Matrix4.identity()
            ..setRow(0, _row(rows, i))
            ..setRow(1, _row(rows, i + 4))
            ..setRow(2, _row(rows, i + 8)),
      ],
      shades: arrays['crown.shades']! as Float32List,
      exposure: arrays['crown.exposure']! as Float32List,
    );
  }

  static Vector4 _row(List<num> m, int at) => Vector4(
    m[at].toDouble(),
    m[at + 1].toDouble(),
    m[at + 2].toDouble(),
    m[at + 3].toDouble(),
  );

  static Uint32List _uint32(List<num> values) =>
      values is Uint32List ? values : Uint32List.fromList(values.cast<int>());
}
