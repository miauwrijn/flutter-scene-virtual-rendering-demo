import 'dart:typed_data';

import 'package:flutter_scene/gpu.dart' as gpu;
import 'package:flutter_scene/scene.dart';

import 'package:vector_math/vector_math.dart' show Vector2;

import 'sky.dart';
import 'sky_tables.dart';

/// Draws the clouds and the haze in front of the scene, at a third of the resolution.
class AtmospherePass extends CustomRenderPass {
  AtmospherePass(this._sky, this._tables, gpu.ShaderLibrary shaders)
    : _march = shaders['AtmosphereFragment']!,
      _clouds = shaders['CloudsFragment']!,
      _composite = shaders['AtmosphereCompositeFragment']!;

  /// The share of the view's width and height it is computed at.
  static const double resolution = 1 / 3;

  final Sky _sky;
  final SkyTables _tables;
  final gpu.Shader _march;
  final gpu.Shader _clouds;
  final gpu.Shader _composite;

  /// Which texel of each two by two gets new clouds, frame by frame.
  static const List<List<double>> _turns = [
    [0, 0],
    [1, 1],
    [1, 0],
    [0, 1],
  ];
  int _frame = 0;

  Float32List? _lastCamera;
  Vector2 _lastDrift = Vector2.zero();

  /// `CameraBefore` of shaders/sky/atmosphere.frag, and keeps [camera] for the
  /// next frame.
  ByteData _cameraBefore(ByteData camera, {required bool isKnown}) {
    final now = Float32List.sublistView(camera);
    final before = Float32List.fromList(_lastCamera ?? now);
    final drift = _sky.drift;
    before[16] += drift.x - _lastDrift.x;
    before[18] += drift.y - _lastDrift.y;
    before[19] = isKnown && _lastCamera != null ? 1 : 0;
    _lastCamera = now;
    _lastDrift = drift;
    return ByteData.sublistView(before);
  }

  @override
  String get name => 'Atmosphere';

  @override
  RenderStage get stage => RenderStage.afterScene;

  @override
  Set<RenderInput> get inputs => const {RenderInput.depth};

  @override
  void execute(RenderPassContext context) {
    final depth = context.sceneDepthLinear;
    if (depth == null) return;
    final target = context.createTransientTarget(
      'atmosphere',
      scale: resolution,
    );
    final kept = context.getHistoryTarget('clouds', scale: resolution);
    final clouds = context.createTransientTarget(
      'clouds',
      scale: resolution / 2,
    );
    final camera = context.cameraInfo;
    final turn = ByteData.sublistView(
      Float32List.fromList([
        ..._turns[_frame++ % 4],
        kept.current.width.toDouble(),
        kept.current.height.toDouble(),
      ]),
    );
    context
      ..applyShader(
        _clouds,
        target: clouds,
        textures: {
          'cloud_lattice': _tables.lattice,
          'cloud_map': _tables.cloudMap,
          for (final MapEntry(:key, :value) in _sky.tables.entries)
            key: value.gpuTexture,
        },
        uniforms: {
          'SkyInfo': _sky.info,
          'CloudMapInfo': _tables.cloudMapInfo,
          'CloudTurn': turn,
          'PostCameraInfo': camera,
        },
      )
      ..applyShader(
        _march,
        targets: [target, kept.current],
        textures: {
          'scene_depth': depth,
          'air_table': _tables.air,
          'clouds': clouds,
          'clouds_before': kept.previous,
          for (final name in const [
            'transmittance_table',
            'multiple_scattering_table',
          ])
            name: _sky.tables[name]!.gpuTexture,
        },
        uniforms: {
          'SkyInfo': _sky.info,
          'CloudTurn': turn,
          'PostCameraInfo': camera,
          'CameraBefore': _cameraBefore(camera, isKnown: kept.valid),
        },
      )
      ..applyShader(
        _composite,
        textures: {'scene_depth': depth, 'atmosphere': target},
      );
  }
}
