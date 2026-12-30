import 'dart:typed_data';

import 'package:flutter_scene/gpu.dart' as gpu;
import 'package:flutter_scene/scene.dart';

/// Draws what an eye in the water sees, and the waterline over a lens that is
/// half in it.
class WaterlinePass extends CustomRenderPass {
  WaterlinePass(this._sea, gpu.ShaderLibrary shaders)
    : _shader = shaders['WaterlineFragment']!;

  /// How far from the sea's level the eye can meet a wave (m).
  static const double _reach = 0.9;

  /// The thickness of the film on the lens as a share of the view's height.
  static const double _film = 0.016;

  final Node _sea;
  final gpu.Shader _shader;

  double _seconds = 0;
  double _daylight = 1;

  /// Follows the sea's clock, and only draws when [eyeHeight] is near the
  /// water or under it.
  void update(
    double seconds, {
    required double eyeHeight,
    required double daylight,
  }) {
    _seconds = seconds;
    _daylight = daylight;
    enabled = _sea.visible && eyeHeight < _reach;
  }

  @override
  String get name => 'Waterline';

  @override
  RenderStage get stage => RenderStage.afterScene;

  @override
  Set<RenderInput> get inputs => const {RenderInput.depth};

  @override
  void execute(RenderPassContext context) {
    final depth = context.sceneDepthLinear;
    if (depth == null) return;
    final size = context.dimensions;
    context.applyShader(
      _shader,
      textures: {
        'scene_depth': depth,
        'sea_mask': context.drawObjects(
          filter: NodeFilter.where((node) => identical(node, _sea)),
        ),
      },
      // A blend of two sides is neither.
      samplers: {'sea_mask': gpu.SamplerOptions()},
      uniforms: {
        'PostCameraInfo': context.cameraInfo,
        'WaterInfo': ByteData.sublistView(
          Float32List.fromList([
            _seconds,
            _daylight,
            _reach,
            0,
            1 / size.width,
            1 / size.height,
            (size.height * _film).clamp(2, 64),
            0,
          ]),
        ),
      },
    );
  }
}
