import 'package:flutter_test/flutter_test.dart';
import 'package:virtual_rendering_demo/app/viewpoints.dart';
import 'package:virtual_rendering_demo/island/island_map.dart';
import 'package:virtual_rendering_demo/plants/placement.dart';
import 'package:virtual_rendering_demo/plants/plant_model.dart';
import 'package:virtual_rendering_demo/terrain/ground_grid.dart';

void main() {
  final map = IslandMap.generate(clearings: Viewpoint.clearings);

  test('the islands come out the same every time', () {
    final again = IslandMap.generate(clearings: Viewpoint.clearings);
    expect(again.heights, map.heights);
    expect(again.layers, map.layers);
    expect(again.growth, map.growth);
  });

  test('the ground layers of a cell add up to a whole', () {
    for (var i = 0; i < map.layers.length; i += 4) {
      final sum =
          map.layers[i] +
          map.layers[i + 1] +
          map.layers[i + 2] +
          map.layers[i + 3];
      expect(sum, 255, reason: 'cell ${i ~/ 4}');
    }
  });

  test('every viewpoint is over the ground and the sea', () {
    for (final viewpoint in Viewpoint.all) {
      final eye = viewpoint.eye;
      expect(eye.y, greaterThan(0), reason: viewpoint.name);
      expect(
        eye.y,
        greaterThan(map.heightAt(eye.x, eye.z)),
        reason: viewpoint.name,
      );
    }
  });

  test('plants stand on the islands', () {
    final placement = Placement.on(map);
    expect(placement.plants, isNotEmpty);
    for (final MapEntry(key: species, value: transforms)
        in placement.plants.entries) {
      expect(transforms.length % 16, 0);
      for (var i = 0; i < transforms.length; i += 16) {
        expect(
          IslandMap.contains(transforms[i + 12], transforms[i + 14]),
          isTrue,
          reason: species.name,
        );
      }
    }
  });

  test('bare and grassy ground leave no gap between them', () {
    final grid = GroundGrid.of(map, divisions: 1);
    // The cells of the grid that a mesh covers.
    Set<(int, int)> cells(TriangleMesh mesh) {
      final p = mesh.positions, found = <(int, int)>{};
      for (var i = 0; i < mesh.indices.length; i += 6) {
        final corner = mesh.indices[i] * 3;
        found.add((
          ((p[corner] - IslandMap.originX) / grid.step).round(),
          ((p[corner + 2] - IslandMap.originZ) / grid.step).round(),
        ));
      }
      return found;
    }

    final (:bare, :grassy) = grid.meshes(map);
    final sand = cells(bare), grass = cells(grassy);
    expect(sand, isNotEmpty);
    expect(grass.length, greaterThan(100));
    // Neighbors of different meshes share a cell of both.
    for (final (x, z) in grass.difference(sand)) {
      for (var dz = -1; dz <= 1; dz++) {
        for (var dx = -1; dx <= 1; dx++) {
          expect(grass, contains((x + dx, z + dz)));
        }
      }
    }
  });
}
