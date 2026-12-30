import 'dart:async';

import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:flutter_scene/gpu.dart' as gpu;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import '../island/island_map.dart';
import '../plants/placement.dart';
import '../plants/plant_field.dart';
import '../plants/plant_materials.dart';
import '../plants/plant_model.dart';
import '../rendering/bake_cache.dart';
import '../sky/atmosphere_pass.dart';
import '../sky/sky.dart';
import '../sky/sky_tables.dart';
import '../tentacles/tentacles.dart';
import '../terrain/ground_grid.dart';
import '../terrain/sand_relief.dart';
import '../terrain/terrain.dart';
import '../water/sea.dart';
import '../water/waterline_pass.dart';
import '../wreck/shipwreck.dart';
import 'demo_settings.dart';
import 'viewpoints.dart';

/// The islands in a [Scene], lit and moving.
class IslandScene {
  IslandScene._(
    this._scene,
    this._terrain,
    this._sea,
    this._sky,
    this._plantMaterials,
    this._plants,
    this._cache,
    this._skyTables,
    this._atmosphere,
    this._waterline,
  );

  final Scene _scene;
  final Terrain _terrain;
  final Sea _sea;
  final Sky _sky;
  final PlantMaterials _plantMaterials;
  final PlantField _plants;
  final BakeCache _cache;
  final SkyTables _skyTables;
  final AtmospherePass _atmosphere;
  final WaterlinePass _waterline;
  Node? _wreck;
  Tentacles? _tentacles;
  DemoSettings? _settings;

  final DirectionalLight _sun = DirectionalLight(
    castsShadow: true,
    // Past the farthest island in view, since a forest turns much lighter where
    // its trees stop shading each other.
    shadowMaxDistance: 1500,
    angularRadius: 0.0047,
  );

  final VirtualShadowMap _shadows = VirtualShadowMap(
    // Farther plants keep the shadow of a calm day, which stays cached.
    vertexAnimationDistance: 40,
    // 192 MB. A forest seen from above wants over two thousand, and with fewer
    // the shadows of its trees run together.
    maxPages: kIsWeb ? 1024 : 3072,
  );

  /// The time the sky's light was last baked for.
  double? _bakedTime;

  /// Makes the islands and adds them to [scene]. The rest is still to
  /// [populate].
  static Future<IslandScene> load(
    Scene scene,
    void Function(String step) onStep,
  ) async {
    final shaders = (await gpu.loadShaderLibraryAsync(
      await gpu.resolveShaderBundleKey('island'),
    ))!;
    onStep('Raising the islands');
    final ((map, grid, meshes, placement), sandRelief) = await (
      compute(_makeIsland, Viewpoint.clearings),
      SandRelief.load(),
    ).wait;
    onStep('Shaping the ground');
    final cache = BakeCache();
    final (terrain, sea, sky) = await (
      Terrain.load(map, grid, meshes, sandRelief, cache, shaders),
      Sea.load(map, shaders),
      Sky.load(shaders),
    ).wait;
    final materials = await PlantMaterials.load(terrain.bindBlend);
    final plants = PlantField(placement, materials, cache);
    final skyTables = SkyTables(sky, shaders);
    sky.view.setTexture('air_table', skyTables.air, sampler: SkyTables.linear);
    final island = IslandScene._(
      scene,
      terrain,
      sea,
      sky,
      materials,
      plants,
      cache,
      skyTables,
      AtmospherePass(sky, skyTables, shaders),
      WaterlinePass(sea.node, shaders),
    ).._setUp();
    scene
      ..add(terrain.node)
      ..add(sea.node)
      ..add(plants.node);
    return island;
  }

  /// Adds the wreck, the tentacles and the plants, each once it is baked.
  Future<void> populate(void Function(String? step) onStep) async {
    onStep('Sinking the ship');
    await Future.wait([
      Shipwreck.load(_cache).then((wreck) {
        _wreck = wreck;
        _showParts();
        _scene.add(wreck);
      }),
      Tentacles.load(_cache).then((tentacles) {
        _tentacles = tentacles..update(_seconds);
        _showParts();
        _scene.add(tentacles.node);
      }),
    ]);
    await _plants.grow(
      (done, total) =>
          onStep(done < total ? 'Growing plants, $done of $total' : null),
    );
  }

  static (
    IslandMap,
    GroundGrid,
    ({TriangleMesh bare, TriangleMesh covered}),
    Placement,
  )
  _makeIsland(List<(double, double)> clearings) {
    final map = IslandMap.generate(clearings: clearings);
    // The browser bakes on the page's own thread.
    final grid = GroundGrid.of(map, divisions: kIsWeb ? 1 : 2);
    return (map, grid, grid.meshes(map), Placement.on(map));
  }

  void _setUp() {
    _scene
      ..antiAliasingMode = AntiAliasingMode.taa
      ..directionalLight = _sun
      ..skybox = Skybox(_sky.view)
      ..addRenderPass(_skyTables)
      ..addRenderPass(_waterline)
      ..skyEnvironment = SkyEnvironment(
        _sky.source,
        refresh: SkyEnvironmentRefresh.manual,
      )
      ..toneMapping = ToneMappingMode.agx
      // The plants drawn as meshes would hide the ground's requests for pages.
      ..virtualTextureFeedback.occlusion = false
      // As much detail in a forest as half a million gave before its needles
      // merged sooner.
      ..virtualGeometry.maxClusters = 320 * 1024
      // The sand's relief is shaded from their height map, so larger triangles
      // look the same.
      ..virtualGeometry.displacementPixels = 6
      ..virtualGeometry.collectStatistics = true
      // With two the GPU waits a millisecond or two for each next frame. A third
      // makes the picture follow the camera a little later. With one, a frame
      // that is late waits for the next refresh: 40 or 30 fps on a 120 Hz screen.
      ..maxGpuFramesInFlight = 3;
    _scene.temporalAntiAliasing
      ..minimumCurrentWeight = 0.08
      ..sharpness = 0;
    _scene.globalIllumination.technique =
        GlobalIlluminationTechnique.surfaceCache;
    // A quarter of the engine's rays. Light settles a little later and looks the
    // same.
    _scene.globalIllumination.surfaceCache
      ..maxRaysPerFrame = 1 << 14
      ..updateInterval = 2
      // The longest rays through the forests held up all others.
      ..maxRaySteps = 256
      // Half a kilometre around the eye. Crowns turn from dark to lit where it
      // ends, which showed at the 64 metres of five.
      ..cascadeCount = kIsWeb ? 5 : 8;
    if (kIsWeb) {
      _scene.globalIllumination.surfaceCache
        ..raysPerPatch = 2
        ..maxRaysPerFrame = 1 << 14
        ..maxPatches = 1 << 14
        ..spatialSampleCount = 4
        ..lookupSampleCount = 4
        ..denoisePassCount = 2;
    }
    _scene.ambientOcclusion
      ..enabled = true
      ..method = AmbientOcclusionMethod.groundTruth
      ..radius = 0.4;
    _scene.autoExposure
      ..enabled = true
      ..strength = 0.7
      ..minEv = -3
      ..maxEv = 2
      ..compensation = 0.6;
    _scene.postProcess
      ..bloom.enabled = true
      ..bloom.intensity = 0.1
      ..colorGrading.enabled = true
      ..colorGrading.saturation = 1.15
      ..colorGrading.temperature = 0.1;
  }

  void apply(DemoSettings settings) {
    _settings = settings;
    _showParts();
    _applyEffects(settings);
    final view = settings.debugView;
    _scene.virtualGeometry
      ..enabled = settings.virtualGeometry
      ..debugView = view.geometry;
    _scene.virtualShadowMap = settings.virtualShadows
        ? (_shadows..debugView = view.shadows)
        : null;
    _scene.globalIllumination
      ..enabled = settings.surfaceCache
      ..surfaceCache.debugView = view.cache;
    _terrain
      ..usesVirtualGeometry = settings.virtualGeometry
      ..view = view.ground;
    _plants.usesVirtualGeometry = settings.virtualGeometry;
    _plantMaterials.hasWind = settings.wind;
    _sky
      ..hasClouds = settings.clouds
      ..timeOfDay = settings.timeOfDay;
    _light();
  }

  /// Shows and hides what is there so far.
  void _showParts() {
    final hidden = _settings?.hidden ?? const {};
    for (final part in ScenePart.values) {
      final isShown = !hidden.contains(part);
      switch (part) {
        case ScenePart.ground:
          _terrain.node.visible = isShown;
        case ScenePart.sea:
          _sea.node.visible = isShown;
        case ScenePart.wreck:
          _wreck?.visible = isShown;
        case ScenePart.tentacles:
          _tentacles?.node.visible = isShown;
        case ScenePart.pines ||
            ScenePart.palms ||
            ScenePart.shrubs ||
            ScenePart.grass ||
            ScenePart.stones:
          _plants.show(part.plants!, isShown);
      }
    }
  }

  void _applyEffects(DemoSettings settings) {
    final hasAtmosphere = _scene.renderPasses.contains(_atmosphere);
    if (settings.atmosphere && !hasAtmosphere) {
      // The haze belongs to the air, so the water goes over it.
      _scene
        ..removeRenderPass(_waterline)
        ..addRenderPass(_atmosphere)
        ..addRenderPass(_waterline);
    } else if (!settings.atmosphere && hasAtmosphere) {
      _scene.removeRenderPass(_atmosphere);
    }
    // Setting it bakes the ground's shape again, so only on a change.
    if (settings.sandRelief != _hasRelief) {
      _terrain.hasRelief = _hasRelief = settings.sandRelief;
    }
    _scene
      ..ambientOcclusion.enabled = settings.contactShadows
      ..postProcess.bloom.enabled = settings.bloom
      ..postProcess.colorGrading.enabled = settings.colorGrading
      ..autoExposure.enabled = settings.autoExposure;
    final antiAliasing = settings.antiAliasing
        ? AntiAliasingMode.taa
        : AntiAliasingMode.none;
    if (_scene.antiAliasingMode != antiAliasing) {
      _scene.antiAliasingMode = antiAliasing;
    }
  }

  bool _hasRelief = true;

  void _light() {
    if (_bakedTime == _sky.timeOfDay) return;
    _bakedTime = _sky.timeOfDay;
    final sunlight = _sky.sunlight;
    final strongest = sunlight.r > 0 ? sunlight.r : 1.0;
    _sun
      ..direction = -_sky.towardSun
      ..color = sunlight / strongest
      ..intensity = sunlight.r;
    _sky.update(_seconds);
    _scene.skyEnvironment?.invalidate();
  }

  double _seconds = 0;
  Duration _before = Duration.zero;

  /// Moves the sea, the clouds and the light to [elapsed], [delta] seconds after
  /// the last.
  void update(Duration elapsed, double delta, Vector3 eye) {
    if (_settings?.motion ?? true) {
      _seconds += (elapsed - _before).inMicroseconds / 1e6;
    }
    _before = elapsed;
    _sky.update(_seconds);
    _terrain.update(_seconds);
    _plantMaterials.update(delta);
    _plants.update(eye);
    _tentacles?.update(_seconds);
    _sea.update(_seconds, eye, daylight: _sky.daylight);
    _waterline.update(_seconds, eyeHeight: eye.y, daylight: _sky.daylight);
  }

  void dispose() => _terrain.dispose();
}
