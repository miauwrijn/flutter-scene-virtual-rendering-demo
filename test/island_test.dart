import 'package:virtual_rendering_demo/terrain/sand_relief.dart';
import 'package:virtual_rendering_demo/plants/species.dart';
import 'package:virtual_rendering_demo/plants/strap_leaves.dart';
import 'dart:io';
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

  test('bare and covered ground leave no gap between them', () {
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

    final (:bare, :covered) = grid.meshes(map);
    final sand = cells(bare), grass = cells(covered);
    expect(sand, isNotEmpty);
    expect(grass.length, greaterThan(100));
    // Where the sea hides the ground there is none.
    bool isDeep(int x, int z) =>
        x < 0 ||
        z < 0 ||
        x >= grid.side - 1 ||
        z >= grid.side - 1 ||
        [
          for (final row in [z, z + 1])
            for (final column in [x, x + 1])
              grid.heights[row * grid.side + column],
        ].every((height) => height < -16);
    // Neighbors of different meshes share a cell of both.
    for (final (x, z) in grass.difference(sand)) {
      for (var dz = -1; dz <= 1; dz++) {
        for (var dx = -1; dx <= 1; dx++) {
          if (isDeep(x + dx, z + dz)) continue;
          expect(grass, contains((x + dx, z + dz)));
        }
      }
    }
  });

  test('the bed of the sea comes up through the relief of the sand', () {
    final grid = GroundGrid.of(map, divisions: 1);
    final (:bare, :covered) = grid.meshes(map);
    double groundAt(TriangleMesh mesh, int i) {
      final column = ((mesh.positions[i] - IslandMap.originX) / grid.step)
          .round();
      final row = ((mesh.positions[i + 2] - IslandMap.originZ) / grid.step)
          .round();
      return grid.heights[row * grid.side + column];
    }

    var deep = 0;
    for (var i = 0; i < covered.positions.length; i += 3) {
      final ground = groundAt(covered, i);
      final lift = covered.positions[i + 1] - ground;
      if (ground < -0.5) {
        deep++;
        expect(lift, closeTo(SandRelief.depth / 2, 1e-4));
      } else if (ground > 0.4) {
        expect(lift, 0);
      } else if (ground > 0 && ground < 0.3) {
        expect(lift, closeTo(-SandRelief.depth / 2, 1e-4));
      }
    }
    expect(deep, greaterThan(100));
    for (var i = 0; i < bare.positions.length; i += 3) {
      expect(bare.positions[i + 1], groundAt(bare, i));
    }
  });

  test('every leaflet of a palm has a length and a width', () {
    for (final species in Species.values.where((s) => s.hasStraps)) {
      final crown = PlantModel.parse(
        File('assets/plants/${species.model}.plant').readAsBytesSync(),
      ).crown!;
      final twig = crown.twig, coords = StrapLeaves.texCoords(crown);
      for (var i = 0; i < twig.triangleCount; i++) {
        final [a, b, c] = twig.indices.sublist(i * 3, i * 3 + 3);
        double u(int v) => coords[v * 2];
        double v(int at) => coords[at * 2 + 1];
        final area =
            ((u(b) - u(a)) * (v(c) - v(a)) - (u(c) - u(a)) * (v(b) - v(a)))
                .abs();
        expect(area > 1e-6, !crown.stemOfTriangle[i], reason: species.name);
      }
    }
  });
}
