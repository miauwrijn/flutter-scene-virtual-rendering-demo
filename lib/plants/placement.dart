import 'dart:math' as math;
import 'dart:typed_data';

import 'package:vector_math/vector_math.dart';

import '../island/archipelago.dart';
import '../island/island_map.dart';
import '../island/value_noise.dart';
import 'species.dart';

/// Where every plant and stone of the island stands. Takes a second or two, so
/// make it on another isolate.
class Placement {
  Placement._(this.plants, this.grass, this.boulders);

  /// The transforms of each species, 16 floats each.
  final Map<Species, Float32List> plants;

  /// The transforms of the patches of grass, by how dense they are.
  final List<Float32List> grass;
  final Float32List boulders;

  /// The width of a patch of grass (m).
  static const double patchSize = 2;

  /// The share of a patch's blades in each of [grass].
  static const List<double> patchDensities = [0.35, 0.65, 1];

  factory Placement.on(IslandMap map) =>
      Placement._(_plant(map), _layGrass(map), _pack(_placeBoulders(map)));

  static Map<Species, Float32List> _plant(IslandMap map) {
    final transforms = {for (final s in Species.values) s: <Matrix4>[]};
    for (final (i, planting) in Planting.island.indexed) {
      final total = planting.shares.values.reduce((a, b) => a + b);
      // One in each cell of a grid, somewhere inside it.
      final spacing = math.sqrt(10000 / planting.perHectare);
      final side = (IslandMap.extent / spacing).floor();
      for (var row = 0; row < side; row++) {
        for (var column = 0; column < side; column++) {
          double random(int salt) =>
              ValueNoise.lattice(column, row, 100 + i * 10 + salt);
          final x = IslandMap.originX + (column + random(0)) * spacing;
          final z = IslandMap.originZ + (row + random(1)) * spacing;
          if (random(2) >= map.growthAt(planting.on, x, z)) continue;
          final height = map.heightAt(x, z);
          final (lowest, highest) = planting.elevation;
          if (height < lowest || height > highest) continue;
          if (map.slopeAt(x, z) > planting.steepest) continue;
          var pick = random(3) * total;
          final species = planting.shares.entries
              .firstWhere(
                (share) => (pick -= share.value) < 0,
                orElse: () => planting.shares.entries.last,
              )
              .key;
          final (smallest, largest) = planting.scale;
          final scale = smallest + (largest - smallest) * random(4);
          transforms[species]!.add(
            Matrix4.translationValues(x, height - 0.05 * scale, z)
              ..rotateY(random(5) * 2 * math.pi)
              ..scaleByDouble(scale, scale, scale, 1),
          );
        }
      }
    }
    return {for (final e in transforms.entries) e.key: _pack(e.value)};
  }

  static List<Float32List> _layGrass(IslandMap map) {
    final patches = [for (final _ in patchDensities) <Matrix4>[]];
    final side = (IslandMap.extent / patchSize).floor();
    for (var row = 0; row < side; row++) {
      for (var column = 0; column < side; column++) {
        final x = IslandMap.originX + (column + 0.5) * patchSize;
        final z = IslandMap.originZ + (row + 0.5) * patchSize;
        final grass = map.growthAt(Growth.grass, x, z);
        final random = ValueNoise.lattice(column, row, 200);
        if (grass < 0.12 + 0.1 * random) continue;
        final height = map.heightAt(x, z);
        final normal = map.normalAt(x, z);
        if (height < 0.25 || normal.y < 0.64) continue;
        // Sheared to lie on the slope with its blades upright.
        final lie = Matrix4.translationValues(x, height, z)
          ..setEntry(1, 0, -normal.x / normal.y)
          ..setEntry(1, 2, -normal.z / normal.y);
        final tall = 0.75 + 0.6 * ValueNoise.at(x, z, 9, 201);
        final turn = (random * 4).floor() * math.pi / 2;
        final density = patchDensities.indexWhere((d) => grass <= d);
        patches[density < 0 ? patches.length - 1 : density].add(
          lie
            ..rotateY(turn)
            ..scaleByDouble(1, tall, 1, 1),
        );
      }
    }
    return [for (final p in patches) _pack(p)];
  }

  /// Boulders in the shallows at the ends of the cays, and outcrops where the
  /// hills are steep.
  static List<Matrix4> _placeBoulders(IslandMap map) {
    final boulders = <Matrix4>[];
    void place(double x, double z, int salt, {bool isOutcrop = false}) {
      final random = ValueNoise.lattice(boulders.length, salt, 82);
      final scale = isOutcrop ? 1.6 + 3.2 * random : 0.9 + 1.5 * random;
      final ground = [
        map.heightAt(x, z),
        for (final (dx, dz) in const [(1, 1), (1, -1), (-1, 1), (-1, -1)])
          map.heightAt(x + dx * scale, z + dz * scale),
      ];
      // Bedrock that breaks through, from its lowest corner on a slope.
      final height = isOutcrop
          ? ground.reduce(math.min) - 0.18 * scale
          : ground.reduce((a, b) => a + b) / 5 - 0.44 * scale;
      final turn = ValueNoise.lattice(boulders.length, salt, 83);
      boulders.add(
        Matrix4.translationValues(x, height, z)
          ..rotateY(turn * 2 * math.pi)
          ..scaleByDouble(scale, scale, scale, 1),
      );
    }

    for (final (k, islet) in Archipelago.islets.indexed) {
      double random(int j, int salt) => ValueNoise.lattice(j, k, salt) - 0.5;
      if (islet.kind == IsletKind.mangrove) continue;
      final end = 0.94 * islet.length * (random(1, 84) < 0 ? -1 : 1);
      for (var j = 0; j < 14; j++) {
        final x = islet.x + end * math.cos(islet.turn) + 40 * random(j, 85);
        final z = islet.z + end * math.sin(islet.turn) + 40 * random(j, 86);
        final height = map.heightAt(x, z);
        if (height > -0.7 && height < 1.1) place(x, z, k);
      }
      if (islet.kind != IsletKind.hill) continue;
      var outcrops = 0;
      for (var j = 0; j < 700 && outcrops < 70; j++) {
        final x = islet.x + 2 * islet.length * random(j, 87);
        final z = islet.z + 2 * islet.length * random(j, 88);
        final isHill =
            map.heightAt(x, z) > 6 &&
            map.slopeAt(x, z) > 0.34 &&
            ValueNoise.at(x, z, 46, 9) > 0.5;
        if (!isHill) continue;
        place(x, z, 40 + k, isOutcrop: true);
        outcrops++;
      }
    }
    return boulders;
  }

  static Float32List _pack(List<Matrix4> transforms) {
    final packed = Float32List(transforms.length * 16);
    for (final (i, transform) in transforms.indexed) {
      packed.setAll(i * 16, transform.storage);
    }
    return packed;
  }
}
