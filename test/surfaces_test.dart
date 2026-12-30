import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:virtual_rendering_demo/tentacles/tentacle_mesh.dart';
import 'package:virtual_rendering_demo/terrain/sand_relief.dart';

void main() {
  test('the sand relief stays in range and repeats without a seam', () {
    const size = SandRelief.size, side = size ~/ SandRelief.repeats;
    final heights = SandRelief.layOut(
      Float32List.fromList([
        for (var row = 0; row < side; row++)
          for (var column = 0; column < side; column++)
            0.5 +
                0.2 * math.sin(2 * math.pi * 3 * row / side) +
                0.2 * math.cos(2 * math.pi * 5 * column / side),
      ]),
    );
    double at(int row, int column) => heights[row * size + column];
    var step = 0.0, seam = 0.0;
    for (var i = 0; i < size; i++) {
      seam += (at(i, 0) - at(i, size - 1)).abs();
      seam += (at(0, i) - at(size - 1, i)).abs();
      step += (at(i, size ~/ 2) - at(i, size ~/ 2 + 1)).abs();
      step += (at(size ~/ 2, i) - at(size ~/ 2 + 1, i)).abs();
    }
    expect(heights.every((height) => height >= 0 && height <= 1), isTrue);
    expect(seam, lessThan(step * 1.5));
  });

  test('every vertex of a tentacle follows joints that exist', () {
    final (joints, weights) = TentacleMesh.skin(TentacleMesh.build().positions);
    expect(joints.every((j) => j >= 0 && j < TentacleMesh.joints), isTrue);
    var worst = 0.0;
    for (var i = 0; i < weights.length; i += 4) {
      final sum = weights[i] + weights[i + 1] + weights[i + 2] + weights[i + 3];
      if ((sum - 1).abs() > worst) worst = (sum - 1).abs();
    }
    expect(worst, lessThan(1e-5));
  });
}
