import 'package:flutter_test/flutter_test.dart';
import 'package:virtual_rendering_demo/tentacles/tentacle_mesh.dart';
import 'package:virtual_rendering_demo/terrain/sand_relief.dart';

void main() {
  test('the sand relief stays in range and repeats without a seam', () {
    final heights = SandRelief.build();
    const size = SandRelief.size;
    var step = 0.0, seam = 0.0;
    for (var row = 0; row < size; row++) {
      final first = heights[row * size], last = heights[(row + 1) * size - 1];
      seam += (first - last).abs();
      step += (first - heights[row * size + 1]).abs();
    }
    expect(heights.every((height) => height >= 0 && height <= 1), isTrue);
    expect(seam, lessThan(step * 2));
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
