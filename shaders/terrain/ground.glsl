// The ground as both of its materials draw it: its virtual texture, and what
// changes with the time, the eye or the sun: the wash of the waves, the sand's
// grain up close, the shadows of the relief and the shade of far woods.

#include <water/surf.glsl>

float GrainHash(vec2 p) {
  vec3 q = fract(mod(p, 1024.0).xyx * 0.1031);
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

float Grain(vec2 p) {
  vec2 i = floor(p), f = p - i;
  f = f * f * (3.0 - 2.0 * f);
  return mix(
      mix(GrainHash(i), GrainHash(i + vec2(1.0, 0.0)), f.x),
      mix(GrainHash(i + vec2(0.0, 1.0)), GrainHash(i + vec2(1.0)), f.x), f.y);
}

struct Wash {
  // How much a film of water covers, how damp the sand is, how much foam.
  float film;
  float damp;
  float foam;
};

// The wash at [p] on a slope that falls by [fall] metres a metre.
Wash WashAt(vec3 p, float fall, float pixel) {
  Wash wash;
  wash.film = wash.damp = wash.foam = 0.0;
  float run_up = material_params.shore.y;
  if (p.y > run_up * 1.6) return wash;
  vec2 wave = SurfPhase(p.xz, 0.0, material_params.shore.x);
  // Until the next crest lands, the sand holds the wash of the last.
  float number = mod(wave.y + (wave.x < 0.0 ? 63.0 : 64.0), 64.0);
  float strength = SurfStrength(p.xz, number);
  float c = wave.x < 0.0 ? wave.x + 1.0 : wave.x;
  float reach = run_up * (0.75 + 0.5 * SurfNoise(p.xz * 0.5 + number));
  float height = WashHeight(c, strength, reach);
  float edge = max(fall * 0.06, 0.0008);
  float is_dry = smoothstep(-0.15, -0.03, p.y);
  wash.film = (1.0 - smoothstep(-edge, edge, p.y - height)) * is_dry;
  wash.damp = 1.0 - smoothstep(run_up * 0.2, run_up * 1.1, p.y);
  float behind = max((height - p.y) / max(fall, 0.003), 0.0);
  float front = smoothstep(0.0, 0.1, behind) * exp(-behind * 1.4) *
                (1.0 - smoothstep(0.15, 0.7, c));
  bool is_drained = c > 0.22 && p.y > height &&
                    p.y < WashHeight(0.22, strength, reach);
  float left = is_drained ? pow(1.0 - (c - 0.22) / 0.78, 2.0) * 0.42 : 0.0;
  float thickness =
      strength * max(max(front, wash.film * SurfFoam(c, 1.0)), left) * is_dry;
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
  // From afar the ripples are too small to see and only their repeat shows.
  n = normalize(mix(n, vec3(0.0, 1.0, 0.0),
                    smoothstep(0.06, 0.3, pixel) * smoothstep(0.93, 0.98, n.y)));

  // A scan has a texel every few millimetres and is a blur up close.
  for (int i = 0; i < 2; i++) {
    float size = i == 0 ? 0.011 : 0.004;
    float shown = 1.0 - smoothstep(0.2 * size, 0.5 * size, pixel);
    if (shown < 0.01) continue;
    vec2 q = p.xz / size;
    float grain = Grain(q);
    slope -= (vec2(Grain(q + vec2(0.5, 0.0)), Grain(q + vec2(0.0, 0.5))) -
              grain) * 0.9 * shown;
    color *= 1.0 + (grain - 0.5) * 0.4 * shown;
  }

  Wash wash = WashAt(p, sqrt(max(1.0 - n.y * n.y, 0.0)) / max(n.y, 0.05), pixel);
  color *= 1.0 - 0.18 * wash.damp - 0.12 * wash.film;
  roughness = mix(roughness, 0.42, wash.damp * 0.4);
  roughness = mix(roughness, 0.06, wash.film);
  // The bed under the sea mirrors nothing.
  roughness = mix(1.0, roughness, smoothstep(-0.15, -0.03, p.y));
  color = mix(color, vec3(0.86, 0.89, 0.89), wash.foam);
  roughness = mix(roughness, 0.95, wash.foam);

  slope *= 1.0 - clamp(wash.film * 0.85 + wash.damp * 0.3, 0.0, 1.0);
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
