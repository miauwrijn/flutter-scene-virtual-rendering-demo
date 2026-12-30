import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:flutter_scene/gpu.dart' as gpu;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import 'atmosphere.dart';
import 'cloud_noise.dart';

/// How cloudy it is.
class CloudLayer {
  const CloudLayer({
    this.cover = 0.42,
    this.density = 0.37,
    this.base = 700,
    this.thickness = 1000,
    this.noiseSize = 1250,
  });

  /// The share of the sky that is cloud, from 0 to 1.
  final double cover;

  /// From fair weather at 0 to a storm at 1.
  final double density;

  /// Metres over the sea.
  final double base;
  final double thickness;

  /// The width of the pattern the clouds follow (m).
  final double noiseSize;
}

/// The sun, the sky and the state both sky shaders read.
class Sky {
  Sky._(this.source, this.view, this.tables);

  /// The sunlight above the air, in the scene's units.
  static const double illuminance = 4;

  /// Degrees of latitude and the sun's declination in early March.
  static const double _latitude = 9.5;
  static const double _declination = -7.9;

  /// The haze over a warm sea.
  static const double _haze = 1.2;

  /// Metres a second.
  static final Vector2 _wind = Vector2(5, 1.8);

  final ShaderSkySource source;

  /// The same sky for the picture, which reads its light from [SkyTables.air].
  final ShaderSkySource view;

  /// The textures the shaders read, by name.
  final Map<String, Texture2D> tables;

  CloudLayer clouds = const CloudLayer();
  bool hasClouds = true;

  /// Hours since midnight.
  double timeOfDay = 10;

  /// `SkyInfo` of shaders/sky/air.glsl, for this frame.
  ByteData info = ByteData(64);

  static Future<Sky> load(gpu.ShaderLibrary shaders) async {
    final (transmittance, scattering) = await compute(_makeTables, null);
    final noise = await compute((_) => CloudNoise.build(), null);
    Texture2D halves(Uint16List table, int width, int height) =>
        Texture2D.fromData(
          table,
          width,
          height,
          format: DataTextureFormat.rgba16Float,
        );
    final tables = {
      'transmittance_table': halves(
        transmittance,
        Atmosphere.transmittanceWidth,
        Atmosphere.transmittanceHeight,
      ),
      'multiple_scattering_table': halves(
        scattering,
        Atmosphere.scatteringSize,
        Atmosphere.scatteringSize,
      ),
      'cloud_noise': Texture2D.fromData(
        noise,
        CloudNoise.pictureSize,
        CloudNoise.pictureSize,
      ),
    };
    final source = ShaderSkySource(fragmentShader: shaders['SkyFragment']!);
    final view = ShaderSkySource(fragmentShader: shaders['SkyViewFragment']!);
    for (final name in ['transmittance_table', 'multiple_scattering_table']) {
      for (final sky in [source, view]) {
        sky.setTexture(
          name,
          tables[name]!.gpuTexture,
          sampler: tables[name]!.sampledSampler,
        );
      }
    }
    return Sky._(source, view, tables)..update(0);
  }

  static (Uint16List, Uint16List) _makeTables(void _) {
    final transmittance = Atmosphere.transmittanceTable();
    return (
      _toHalves(transmittance),
      _toHalves(Atmosphere.scatteringTable(transmittance)),
    );
  }

  /// 16-bit floats, for values from 0 to 1.
  static Uint16List _toHalves(Float32List values) {
    final bits = Uint32List.sublistView(values);
    return Uint16List.fromList([
      // Too small for a normal half is 0.
      for (final b in bits) math.max(0, ((b >> 13) & 0x3ffff) - (112 << 10)),
    ]);
  }

  /// Toward the sun. North is +z and east is +x.
  Vector3 get towardSun {
    final hour = (timeOfDay - 12) * math.pi / 12;
    final latitude = radians(_latitude), declination = radians(_declination);
    final south =
        math.sin(latitude) * math.cos(declination) * math.cos(hour) -
        math.cos(latitude) * math.sin(declination);
    return Vector3(
      -math.cos(declination) * math.sin(hour),
      math.sin(latitude) * math.sin(declination) +
          math.cos(latitude) * math.cos(declination) * math.cos(hour),
      -south,
    )..normalize();
  }

  /// The sunlight that reaches the ground, linear.
  Vector3 get sunlight =>
      Atmosphere.sunlightAt(math.asin(towardSun.y)) * illuminance;

  /// How bright the day is, from 0 at night to 1.
  double get daylight => (towardSun.y / 0.25).clamp(0.04, 1).toDouble();

  /// How far the wind has carried the clouds in x and z (m).
  Vector2 get drift => _wind * seconds;

  /// The time of the last [update].
  double seconds = 0;

  void update(double seconds) {
    this.seconds = seconds;
    final sun = towardSun;
    // The eye opens up at dusk further than the exposure does here.
    final dusk = ((0.02 - sun.y) / 0.17).clamp(0, 1).toDouble();
    final lift = 1 + 30 * dusk * dusk * (3 - 2 * dusk);
    final floats = Float32List.fromList([
      sun.x, sun.y, sun.z, illuminance * lift,
      clouds.cover, clouds.density, clouds.base, clouds.thickness,
      drift.x, drift.y, clouds.noiseSize, seconds,
      // Steps along the eye's ray and toward the sun.
      kIsWeb ? 16 : 32, kIsWeb ? 3 : 5, _haze, hasClouds ? 1 : 0,
    ]);
    info = ByteData.sublistView(floats);
    source.setUniformBlock('SkyInfo', info);
    view.setUniformBlock('SkyInfo', info);
  }
}
