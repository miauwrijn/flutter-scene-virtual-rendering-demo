// The hook for a material's own mask is internal.
// ignore_for_file: invalid_use_of_internal_member
import 'package:flutter_scene/gpu.dart' as gpu;
import 'package:flutter_scene/scene.dart';

/// The sea, which tells the waterline which side of it is seen where a flat
/// color would only tell where it is.
class SeaMaterial extends FmatMaterial {
  SeaMaterial._(
    this._mask, {
    required super.fragmentShader,
    required super.metadata,
    super.vertexShaders,
  }) : super.loaded();

  final gpu.Shader _mask;

  static Future<FmatMaterial> load(gpu.ShaderLibrary shaders) =>
      loadFmatMaterial(
        'assets/materials/sea.fmat',
        factory:
            ({
              required gpu.Shader fragmentShader,
              required Map<String, Object?> metadata,
              Map<String, gpu.Shader>? vertexShaders,
            }) => SeaMaterial._(
              shaders['SeaMaskFragment']!,
              fragmentShader: fragmentShader,
              metadata: metadata,
              vertexShaders: vertexShaders,
            ),
      );

  @override
  gpu.Shader? get objectMaskShader => _mask;

  // The stage that only writes depth has no normals.
  @override
  bool needsFullVertexForDepth(Geometry geometry) => true;
}
