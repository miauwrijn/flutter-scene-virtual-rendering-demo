import 'dart:typed_data';

import 'package:flutter_scene/gpu.dart' as gpu;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import '../island/island_map.dart';
import '../rendering/colors.dart';
import 'sand_relief.dart';

/// How one layer of the ground looks.
class GroundLayerStyle {
  const GroundLayerStyle({
    required this.tiling,
    required this.contrast,
    required this.displacement,
    required this.pebbles,
    this.tint = (1, 1, 1),
  });

  /// Metres a repeat of the texture covers.
  final double tiling;

  /// How far its heights reach into its neighbors. Small is sharp.
  final double contrast;

  /// Metres from its lowest to its highest point.
  final double displacement;

  /// How many pebbles lie on it, from 0 to 1.
  final double pebbles;

  /// Linear, over the texture.
  final (double, double, double) tint;
}

/// The ground's color, relief and roughness as a virtual texture, down to a
/// centimetre a texel over nearly two kilometres. Only the pages in view are
/// computed, by shaders/terrain/ground_bake.frag.
class GroundTexture {
  GroundTexture._(this._texture);

  static const Map<GroundLayer, GroundLayerStyle> styles = {
    GroundLayer.meadow: GroundLayerStyle(
      tiling: 2.6,
      contrast: 0.1,
      displacement: 0.05,
      pebbles: 0.08,
    ),
    GroundLayer.rock: GroundLayerStyle(
      tiling: 3.6,
      contrast: 0.08,
      displacement: 0.2,
      pebbles: 0.35,
      tint: (0.487, 0.8, 0.878),
    ),
    GroundLayer.sand: GroundLayerStyle(
      tiling: SandRelief.tiling,
      contrast: 0.08,
      displacement: SandRelief.depth,
      pebbles: 0.7,
      tint: (1.447, 1.667, 2.226),
    ),
    GroundLayer.shell: GroundLayerStyle(
      tiling: 1.8,
      contrast: 0.06,
      displacement: 0.1,
      pebbles: 0.9,
      tint: (3.788, 4.447, 5.39),
    ),
  };

  /// Metres from the lowest to the highest point of the relief.
  static const double relief = 0.2;

  final RuntimeVirtualTexture _texture;

  /// Whether every page the view asks for is there.
  bool get isSettled => _texture.isSettled;

  static Future<GroundTexture> load(
    IslandMap map,
    gpu.Shader bakeShader,
  ) async {
    // Read at a chosen mip in the shader, which keeps the four layers of a
    // picture apart.
    const sampling = TextureSampling(
      maxAnisotropy: 1,
      addressMode: gpu.SamplerAddressMode.clampToEdge,
    );
    Future<Texture2D> layers(String name, TextureContent content) =>
        Texture2D.fromAsset(
          'assets/textures/ground_$name.jpg',
          content: content,
          sampling: sampling,
        );
    final (color, normal, surface) = await (
      layers('color', TextureContent.color),
      layers('normal', TextureContent.normal),
      layers('surface', TextureContent.data),
    ).wait;

    final texture = RuntimeVirtualTexture(
      bakeShader: bakeShader,
      layout: VirtualTextureLayout(
        extent: IslandMap.extent,
        finestTexelSize: 0.014,
        poolColumns: 32,
        poolRows: 32,
      ),
      center: Vector2(
        IslandMap.originX + IslandMap.extent / 2,
        IslandMap.originZ + IslandMap.extent / 2,
      ),
      maxAnisotropy: 8,
    );
    void set(String name, Texture2D source) => texture.setTexture(
      name,
      source.gpuTexture,
      sampler: source.sampledSampler,
    );
    set('layer_color', color);
    set('layer_normal', normal);
    set('layer_surface', surface);
    set('layer_shares', _cells(map.layers));
    set('growth', _cells(map.growth));
    set('surface', _surface(map));
    texture.setUniformBlockFromFloats('GroundInfo', _info());
    return GroundTexture._(texture);
  }

  /// Lets a material read the texture (shaders/terrain/ground.glsl).
  void bind(MaterialParameters parameters, {bool withNormal = true}) =>
      _texture.bind(
        parameters,
        name: 'ground',
        samplers: {'ground_albedo': 0, if (withNormal) 'ground_normal': 1},
      );

  void dispose() => _texture.dispose();

  static Texture2D _cells(Uint8List bytes) =>
      Texture2D.fromData(bytes, IslandMap.size, IslandMap.size);

  /// The normal and the height of every cell.
  static Texture2D _surface(IslandMap map) {
    const size = IslandMap.size;
    final texels = Float32List(size * size * 4);
    for (var row = 0; row < size; row++) {
      for (var column = 0; column < size; column++) {
        final normal = map.normalAt(
          IslandMap.originX + column * IslandMap.cellSize,
          IslandMap.originZ + row * IslandMap.cellSize,
        );
        final i = row * size + column;
        texels
          ..setAll(i * 4, normal.storage)
          ..[i * 4 + 3] = map.heights[i];
      }
    }
    return Texture2D.fromData(
      texels,
      size,
      size,
      format: DataTextureFormat.rgba32Float,
    );
  }

  static List<double> _info() {
    final layers = [for (final layer in GroundLayer.values) styles[layer]!];
    // Darker than a blade, for the shade between them.
    final grass = linearColor(0x7F9440) * 0.62;
    return [
      IslandMap.originX, IslandMap.originZ, IslandMap.cellSize,
      IslandMap.size.toDouble(),
      for (final layer in layers) ...[
        layer.tint.$1,
        layer.tint.$2,
        layer.tint.$3,
        0,
      ],
      for (final layer in layers) layer.tiling,
      for (final layer in layers) layer.contrast,
      for (final layer in layers) layer.displacement,
      // The size and strength of the broad variation, and the turn of the
      // hexagons.
      23,
      0.08,
      SandRelief.turn,
      relief,
      grass.r, grass.g, grass.b, 0.85,
      for (final layer in layers) layer.pebbles,
      SandRelief.repeats.toDouble(),
      0,
      0,
      0,
    ];
  }
}
