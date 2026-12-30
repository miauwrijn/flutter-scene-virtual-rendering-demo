import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:virtual_rendering_demo/plants/plant_model.dart';
import 'package:virtual_rendering_demo/plants/species.dart';

void main() {
  test('a mesh is baked again when any of its arrays changes', () {
    // The ground once kept old texture coordinates, so its triangles were not
    // split and took a tenth of a second to draw.
    final mesh = TriangleMesh(
      positions: Float32List(9),
      normals: Float32List(9),
      indices: Uint32List(3),
      texCoords: Float32List(6),
      colors: Float32List(12),
    );
    expect(mesh.arrays, [
      mesh.positions,
      mesh.normals,
      mesh.indices,
      mesh.texCoords,
      mesh.colors,
    ]);
  });

  for (final species in Species.values) {
    test('${species.name} has whole triangles', () {
      final file = File('assets/plants/${species.model}.plant');
      final model = PlantModel.parse(file.readAsBytesSync());
      expect(model.wood ?? model.crown, isNotNull);
      for (final mesh in [?model.wood, ?model.crown?.twig]) {
        final vertices = mesh.positions.length ~/ 3;
        expect(mesh.indices.length % 3, 0);
        expect(mesh.indices.every((index) => index < vertices), isTrue);
        expect(mesh.normals.length, mesh.positions.length);
        expect(mesh.positions.every((value) => value.isFinite), isTrue);
      }
    });
  }
}
