// The ground as both of its materials draw it: its virtual texture, and what
// changes with the time, the eye or the sun: the wash of the waves, the sand's
// grain up close, the shadows of the relief and the shade of far woods.

#include <ground_blend.glsl>
#include <terrain/pebbles.glsl>
#include <water/surf.glsl>

struct Wash {
  // How much a film of water covers, and how damp the sand is.
  float film;
  float damp;
  // How lately the film drained off.
  float drained;
  float foam;
  // How much lies under the sea, and how much the sea has smoothed.
  float sunk;
  float smoothed;
  // The beach without its relief, which a film of water lies as flat as.
  vec3 level;
};

// The wash of the waves at [p].
Wash WashAt(vec3 p, float pixel) {
  Wash wash;
  wash.film = wash.damp = wash.drained = wash.foam = wash.sunk = 0.0;
  wash.smoothed = 0.0;
  wash.level = vec3(0.0, 1.0, 0.0);
  float run_up = material_params.shore.y;
  if (p.y > run_up * 1.6 + 0.1) return wash;
  // By the beach and not its bumps, or every hollow under the wash's reach was
  // wet, however far up the sand. A fifth of them frays the edge.
  Ground beach =
      ReadGround(ground_heights, material_params.ground_heights_area, p.xz);
  float above = mix(beach.height, p.y, 0.2);
  wash.level = beach.normal;
  // Edges are as wide on flat sand as on steep.
  float fall = sqrt(max(1.0 - beach.normal.y * beach.normal.y, 0.0)) /
               max(beach.normal.y, 0.05);
  wash.sunk = 1.0 - smoothstep(-0.15, -0.03, above);
  wash.smoothed = 1.0 - smoothstep(-0.45, -0.02, above);
  if (above > run_up * 1.6) return wash;

  vec2 wave = SurfPhase(p.xz, 0.0, material_params.shore.x);
  // Until the next crest lands, the sand holds the wash of the last.
  float number = mod(wave.y + (wave.x < 0.0 ? 63.0 : 64.0), 64.0);
  float strength = SurfStrength(p.xz, number);
  float c = wave.x < 0.0 ? wave.x + 1.0 : wave.x;
  // In tongues, not along a level line.
  float reach = run_up * (0.75 + 0.5 * SurfNoise(p.xz * 0.5 + number));
  float height = WashHeight(c, strength, reach);
  float edge = max(fall * 0.06, 0.0008);
  wash.film =
      (1.0 - smoothstep(-edge, edge, above - height)) * (1.0 - wash.sunk);
  // Wet as far as the waves come, with a frayed edge that dries.
  float fray = (SurfNoise(p.xz * 0.7) - 0.5) * 0.5 +
               (SurfNoise(p.xz * 3.1) - 0.5) * 0.15;
  wash.damp = 1.0 - smoothstep(run_up * 0.7, run_up * 1.3,
                               above + fray * run_up);
  bool is_drained = c > 0.22 && above > height &&
                    above < WashHeight(0.22, strength, reach);
  wash.drained = is_drained ? 1.0 - (c - 0.22) / 0.78 : 0.0;

  // Churned at the front, and left in patches where the wash drained.
  float behind = (height - above) / max(fall, 0.003);
  float front = smoothstep(-0.05, 0.1, behind) *
                exp(-max(behind, 0.0) * 1.4) *
                (1.0 - smoothstep(0.15, 0.7, c));
  float left = wash.drained * wash.drained * 0.42;
  float thickness = strength * (1.0 - wash.sunk) *
                    max(max(front, wash.film * SurfFoam(c, 1.0)), left);
  wash.foam = FoamCover(clamp(thickness, 0.0, 1.0), FoamPattern(p.xz), pixel);
  return wash;
}

float ReliefHeight(VirtualTexture ground, vec2 p, float texel) {
  return SampleVirtualTextureLod(
             ground_albedo,
             LookupVirtualTextureTexel(ground, ground_pages, p, texel)).a;
}

// Fills [material] for the ground at [p] with the normal [n]. [dx] and [dy] are
// the changes of the position over a pixel.
void ShadeGround(inout MaterialInputs material, vec3 p, vec3 n, vec3 dx,
                 vec3 dy) {
  VirtualTexture ground = MakeVirtualTexture(
      material_params.ground_area, material_params.ground_pool,
      material_params.ground_sampling);
  // The pixel on the slope and not from above, where a cliff is a line that
  // asks for the finest pages.
  float across = length(dx), along = length(dy);
  VirtualTextureLookup at = LookupVirtualTexture(
      ground, ground_pages, p.xz, dx.xz * (across / max(length(dx.xz), 1e-5)),
      dy.xz * (along / max(length(dy.xz), 1e-5)));
  material.metallic = 0.0;
  if (!VirtualTextureReady(ground)) {
    material.base_color = vec4(0.18, 0.19, 0.13, 1.0);
    material.normal = n;
    material.roughness = 0.95;
    PrepareMaterial(material);
    return;
  }
  vec4 color_height = SampleVirtualTexture(ground_albedo, at);
  vec4 slope_roughness = SampleVirtualTexture(ground_normal, at);
  vec3 color = SRGBToLinear(color_height.rgb) * 2.0;
  vec2 slope = slope_roughness.xy * 2.0 - 1.0;
  float roughness = slope_roughness.b;
  float height = color_height.a;
  float pixel = max(across, along);
  // From afar the relief is too small to see and only their repeat shows.
  n = normalize(mix(n, vec3(0.0, 1.0, 0.0),
                    smoothstep(0.06, 0.3, pixel) * smoothstep(0.93, 0.98, n.y)));

  // Grains on a slope as steep as the relief's turn from the sun in dark specks,
  // so flat ground is shaded a little flatter than it is.
  n = normalize(n * mix(vec3(1.0), vec3(0.75, 1.0, 0.75),
                        smoothstep(0.7, 0.9, n.y)));

  // A scan has a texel every few millimetres and is a blur up close.
  for (int i = 0; i < 2; i++) {
    float size = i == 0 ? 0.011 : 0.004;
    float shown = 1.0 - smoothstep(0.2 * size, 0.5 * size, pixel);
    if (shown < 0.01) continue;
    vec2 q = p.xz / size;
    float grain = Grain(q);
    slope -= (vec2(Grain(q + vec2(0.5, 0.0)), Grain(q + vec2(0.0, 0.5))) -
              grain) * 0.6 * shown;
    color *= 1.0 + (grain - 0.5) * 0.4 * shown;
  }

  Wash wash = WashAt(p, pixel);
  // Under the sea sand settles in the hollows and over the pebbles.
  slope *= 1.0 - 0.75 * wash.smoothed;
  height = mix(height, 0.6, 0.7 * wash.smoothed);

  // Two sizes of pebbles, while they are more than a pixel or two across.
  float footprint = 0.7 * max(0.25 * pixel, sqrt(across * along));
  float pebbles = slope_roughness.a * (1.0 - 0.6 * wash.smoothed);
  if (pebbles > 0.01 && footprint < 0.02) {
    vec3 to_eye = normalize(v_viewvector);
    vec2 lean = to_eye.xz / max(to_eye.y, 0.2);
    for (int i = 0; i < 2; i++) {
      float size = i == 0 ? 0.045 : 0.13;
      float shown = 1.0 - smoothstep(0.06 * size, 0.16 * size, footprint);
      if (pebbles * shown < 0.01) continue;
      Pebble pebble = FindPebble(p.xz, lean, size,
                                 pebbles * (i == 0 ? 0.7 : 0.45), footprint);
      color *= mix(1.0, pebble.light, shown);
      float cover = pebble.cover * shown;
      color = mix(color, pebble.color, cover);
      slope = mix(slope, pebble.slope, cover);
      roughness = mix(roughness, 0.6, cover);
    }
  }

  // Water between the grains takes light away, and blue the most.
  color *= mix(vec3(1.0), vec3(0.62, 0.575, 0.52),
               wash.damp * (1.0 - 0.6 * wash.smoothed));
  color *= 1.0 - 0.1 * wash.film;
  color *= mix(vec3(1.0), vec3(0.9, 0.96, 0.98), wash.film * 0.5);
  roughness = mix(roughness, 0.5, wash.damp * 0.3);
  roughness = mix(roughness, 0.3, wash.drained * 0.6);
  roughness = mix(roughness, 0.16, wash.film);
  // The bed under the sea mirrors nothing.
  roughness = mix(roughness, 1.0, wash.sunk);
  color = mix(color, vec3(0.86, 0.89, 0.89), wash.foam);
  roughness = mix(roughness, 0.95, wash.foam);

  // Water that followed every grain and pebble would sparkle as the eye moves.
  n = normalize(mix(n, wash.level, wash.film * 0.9));
  slope *= 1.0 - clamp(wash.film * 0.97 + wash.damp * 0.3, 0.0, 1.0);
  slope *= 0.97 / max(length(slope), 0.97);
  vec3 tangent = normalize(vec3(1.0, 0.0, 0.0) - n * n.x);
  vec3 bitangent = cross(tangent, n);
  float up = sqrt(1.0 - dot(slope, slope));
  material.normal =
      normalize(tangent * slope.x + bitangent * slope.y + n * up);

  // The hollows are darker, in the shade too.
  color *= mix(mix(0.62, 1.12, height), 1.0, wash.film * 0.7) *
           mix(0.88, 1.0, up);

#if !defined(FLUTTER_SCENE_NO_DIRECTIONAL_LIGHT) && \
    !defined(FLUTTER_SCENE_NO_ENGINE_RADIANCE)
  // The shadows of the relief, which no shadow map holds.
  float texel = exp2(at.level) * material_params.ground_area.z /
                (material_params.ground_area.w * material_params.ground_pool.x);
  float shown = smoothstep(0.7, 0.95, n.y) * (1.0 - wash.film) *
                (1.0 - wash.smoothed) *
                (1.0 - smoothstep(0.012, 0.09, texel));
  vec3 to_sun = -normalize(frag_info.directional_light_direction.xyz);
  float level = length(to_sun.xz);
  if (frag_info.has_directional_light > 0.5 && shown > 0.03 &&
      to_sun.y > 0.05 && level > 1e-3) {
    float relief = material_params.relief;
    float reach = min(0.6 * relief * level / to_sun.y, 0.6);
    float shade = 0.0;
    for (int i = 1; i <= 5; i++) {
      float d = reach * float(i * i) / 25.0;
      float over = (ReliefHeight(ground, p.xz + to_sun.xz / level * d, texel) -
                    height) * relief - d * to_sun.y / level;
      shade = max(shade, smoothstep(0.0, 0.1 * relief, over));
    }
    color *= 1.0 - 0.5 * shade * shown;
  }
#endif

  if (material_params.show_pages > 0.5) {
    color = (material_params.show_pages < 1.5 ? VirtualTextureLevelColor(at)
                                              : VirtualTextureResidencyColor(at)) *
            (0.6 + 0.4 * height);
  }
  material.base_color = vec4(color, 1.0);
  material.roughness = clamp(roughness, 0.04, 1.0);
  material.occlusion = 0.7 + 0.3 * height;
  PrepareMaterial(material);
}
