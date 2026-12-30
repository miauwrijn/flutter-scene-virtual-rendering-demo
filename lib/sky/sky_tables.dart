import 'dart:typed_data';

import 'package:flutter_scene/gpu.dart' as gpu;
import 'package:flutter_scene/scene.dart';
// The engine has no public way yet to make a texture that passes draw into and
// that outlives the frame.
// ignore: depend_on_referenced_packages, implementation_imports
import 'package:scene_core/src/gpu/gpu.dart' show gpuContext;
import 'package:vector_math/vector_math.dart' show Vector2;

import 'sky.dart';

/// Works out ahead what the sky's shaders would otherwise repeat for each
/// pixel: the light of the clear sky and where the clouds are. Each is only
/// drawn again once it has changed.
class SkyTables extends CustomRenderPass {
  SkyTables(this._sky, gpu.ShaderLibrary shaders)
    : _latticeShader = shaders['CloudLatticeFragment']!,
      _airShader = shaders['AirTableFragment']!,
      _cloudShader = shaders['CloudMapFragment']!;

  /// The clouds' map reaches half of this in each direction (m). Beyond it the
  /// march works them out itself.
  static const double _mapWidth = 49152;
  static const int _mapSize = 1024;

  /// The map moves along with the eye in whole steps of its texels.
  static const double _mapStep = _mapWidth / _mapSize * 64;

  /// How long the clouds grow before their map is drawn again (s).
  static const double _mapAge = 0.25;

  final Sky _sky;
  final gpu.Shader _latticeShader;
  final gpu.Shader _airShader;
  final gpu.Shader _cloudShader;

  /// `air_table` of shaders/sky/air_lookup.glsl.
  late final gpu.Texture air = _makeTexture(256, 128);

  /// `cloud_lattice` and `cloud_map` of shaders/sky/clouds.glsl.
  late final gpu.Texture lattice = _makeTexture(1024, 1024);
  late final gpu.Texture cloudMap = _makeTexture(_mapSize, _mapSize);

  /// `CloudMapInfo` of shaders/sky/cloud_shape.glsl.
  ByteData cloudMapInfo = ByteData(16);

  static final linear = gpu.SamplerOptions(
    minFilter: gpu.MinMagFilter.linear,
    magFilter: gpu.MinMagFilter.linear,
  );

  bool _hasLattice = false;
  List<double>? _drawnAir;
  List<double>? _drawnClouds;
  double _drawnAt = 0;

  static gpu.Texture _makeTexture(int width, int height) =>
      gpuContext.createTexture(
        gpu.StorageMode.devicePrivate,
        width,
        height,
        format: gpu.PixelFormat.r16g16b16a16Float,
        enableRenderTargetUsage: true,
        enableShaderReadUsage: true,
      );

  @override
  String get name => 'SkyTables';

  @override
  RenderStage get stage => RenderStage.beforeScene;

  @override
  void execute(RenderPassContext context) {
    _drawAir(context);
    if (_sky.hasClouds) _drawClouds(context);
  }

  void _drawAir(RenderPassContext context) {
    final sun = _sky.towardSun;
    final state = [sun.x, sun.y, sun.z];
    if (_isSame(state, _drawnAir)) return;
    _drawnAir = state;
    context.applyShader(
      _airShader,
      target: air,
      textures: {
        for (final name in ['transmittance_table', 'multiple_scattering_table'])
          name: _sky.tables[name]!.gpuTexture,
      },
      uniforms: {'SkyInfo': _sky.info},
    );
  }

  void _drawClouds(RenderPassContext context) {
    if (!_hasLattice) {
      _hasLattice = true;
      context.applyShader(_latticeShader, target: lattice);
    }
    final eye = context.camera.position;
    final middle = (Vector2(eye.x, eye.z) - _sky.drift) / _mapStep
      ..round()
      ..scale(_mapStep);
    final clouds = _sky.clouds;
    final state = [middle.x, middle.y, clouds.cover, clouds.noiseSize];
    final age = (_sky.seconds - _drawnAt).abs();
    if (age < _mapAge && _isSame(state, _drawnClouds)) return;
    _drawnClouds = state;
    _drawnAt = _sky.seconds;
    cloudMapInfo = ByteData.sublistView(
      Float32List.fromList([middle.x, middle.y, _mapWidth, 0]),
    );
    context.applyShader(
      _cloudShader,
      target: cloudMap,
      textures: {'cloud_lattice': lattice},
      uniforms: {'SkyInfo': _sky.info, 'CloudMapInfo': cloudMapInfo},
    );
  }

  static bool _isSame(List<double> a, List<double>? b) {
    if (b == null) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
