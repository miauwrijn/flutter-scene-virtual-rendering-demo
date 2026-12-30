import 'package:flutter_scene/scene.dart';

import '../plants/plant_group.dart';
import '../terrain/terrain.dart';

/// What the picture shows of how it is made.
enum DemoDebugView {
  none('None'),
  clusters('Clusters', geometry: VirtualGeometryDebugView.clusters),
  triangles('Triangles', geometry: VirtualGeometryDebugView.triangles),
  rasterizer('Rasterizer', geometry: VirtualGeometryDebugView.rasterizer),
  instances('Instances', geometry: VirtualGeometryDebugView.instances),
  detail('Detail levels', geometry: VirtualGeometryDebugView.levels),
  shadowMask('Shadow mask', shadows: VirtualShadowDebugView.shadowMask),
  shadowLevels('Shadow levels', shadows: VirtualShadowDebugView.level),
  shadowPages('Shadow pages', shadows: VirtualShadowDebugView.virtualPage),
  cachedPages('Cached shadows', shadows: VirtualShadowDebugView.cachedPage),
  irradiance('Bounced light', cache: SurfaceCacheDebugView.irradiance),
  patches('Light patches', cache: SurfaceCacheDebugView.patches),
  groundLevels('Ground levels', ground: GroundView.levels),
  groundPages('Missing ground', ground: GroundView.missingPages);

  const DemoDebugView(
    this.label, {
    this.geometry = VirtualGeometryDebugView.none,
    this.shadows = VirtualShadowDebugView.none,
    this.cache = SurfaceCacheDebugView.off,
    this.ground = GroundView.shaded,
  });

  final String label;
  final VirtualGeometryDebugView geometry;
  final VirtualShadowDebugView shadows;
  final SurfaceCacheDebugView cache;
  final GroundView ground;
}

/// Something in the scene that can be left out.
enum ScenePart {
  ground('Ground'),
  sea('Sea'),
  pines('Pines', plants: PlantGroup.pines),
  palms('Palms', plants: PlantGroup.palms),
  shrubs('Mangroves and shrubs', plants: PlantGroup.shrubs),
  grass('Grass', plants: PlantGroup.grass),
  stones('Rocks', plants: PlantGroup.stones),
  wreck('Shipwreck'),
  tentacles('Tentacles');

  const ScenePart(this.label, {this.plants});

  final String label;
  final PlantGroup? plants;
}

/// What the panel sets.
class DemoSettings {
  bool virtualGeometry = true;
  bool virtualShadows = true;
  bool surfaceCache = true;
  bool clouds = true;
  bool wind = true;

  /// The clouds and the haze over the scene, with all they cost.
  bool atmosphere = true;
  bool sandRipples = true;
  bool contactShadows = true;
  bool bloom = true;
  bool autoExposure = true;
  bool colorGrading = true;
  bool antiAliasing = true;

  /// Whether the sea, the clouds and the tentacles move.
  bool motion = true;

  /// The parts of the scene left out.
  final Set<ScenePart> hidden = {};

  /// Turns every part and effect on or off, but not virtual geometry, without
  /// which the scene is drawn in another way.
  void setAll(bool on) {
    virtualShadows = surfaceCache = clouds = wind = on;
    atmosphere = sandRipples = contactShadows = bloom = on;
    autoExposure = colorGrading = antiAliasing = motion = on;
    hidden.clear();
    if (!on) hidden.addAll(ScenePart.values);
  }

  /// Hours since midnight.
  double timeOfDay = 10;
  DemoDebugView debugView = DemoDebugView.none;
}
