import 'dart:typed_data';

import 'plant_model.dart';

/// Gives the leaflets of a palm coordinates along and across them, for their
/// fold and veins. They have none of their own.
///
/// They are kept to the middle of the leaf mask, which cuts nothing there.
/// shaders/plants/leaf_blade.glsl takes them back from it.
abstract final class StrapLeaves {
  static const double _left = 0.4, _top = 0.45, _size = 0.1;

  /// Where a leaflet's five vertices lie: two pairs and the tip.
  static const List<(double, double)> _places = [
    (0, 0),
    (0, 1),
    (0.5, 0),
    (0.5, 1),
    (1, 0.5),
  ];

  static Float32List texCoords(Crown crown) {
    final twig = crown.twig;
    final coords = Float32List.fromList(twig.texCoords!);
    final leaves = <int, Set<int>>{};
    for (var i = 0; i < twig.triangleCount; i++) {
      if (crown.stemOfTriangle[i]) continue;
      (leaves[crown.leafOfTriangle[i]] ??= {}).addAll(
        twig.indices.getRange(i * 3, i * 3 + 3),
      );
    }
    for (final leaf in leaves.values) {
      if (leaf.length != _places.length) continue;
      final vertices = leaf.toList()..sort();
      for (final (i, (along, across)) in _places.indexed) {
        coords[vertices[i] * 2] = _left + _size * along;
        coords[vertices[i] * 2 + 1] = _top + _size * across;
      }
    }
    return coords;
  }
}
