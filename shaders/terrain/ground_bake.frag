// The ground, computed once for each texel of its virtual texture: four layers
// of scanned textures without a visible repeat, laid on from three sides,
// blended by their heights, and the color of the meadow where grass grows.
//
//   layer 0: rgb half the color, sRGB encoded, a the height of the relief.
//   layer 1: rg the slope of the normal along x and z, b the roughness.

#include <noise.glsl>
#include <virtual_texture_bake.glsl>
#include <terrain/hex_tiling.glsl>

// GroundTexture in lib/terrain/ground_texture.dart.
uniform GroundInfo {
  // The first cell's center, a cell's width (m) and the cells along a side.
  vec4 site;
  vec4 tint[4];
  // One value for each layer: metres a repeat, how sharply it is blended by
  // height, metres from its lowest to its highest point.
  vec4 tiling;
  vec4 contrast;
  vec4 displacement;
  // Size and strength of the broad variation, the turn of the hexagons, the
  // height of the whole relief (m).
  vec4 options;
  // The color of the grass.
  vec4 meadow;
  // The width of a repeat of the sand's relief and its depth (m).
  vec4 sand;
}
ground;

// The share of each layer in a cell, and how much grass grows there.
uniform sampler2D layer_shares;
uniform sampler2D growth;
// The heights the ground's triangles are displaced by (SandRelief).
uniform sampler2D sand_relief;
// x, y and z the normal, w the height.
uniform highp sampler2D surface;
// The four layers side by side, two in a row. The last holds occlusion,
// roughness and height.
uniform sampler2D layer_color;
uniform sampler2D layer_normal;
uniform sampler2D layer_surface;

out vec4 frag_color;

vec3 ToLinear(vec3 c) {
  return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)),
             step(0.04045, c));
}

vec3 ToSrgb(vec3 c) {
  return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055,
             step(0.0031308, c));
}

float Noise(highp vec2 p, int seed) { return NoiseSimplex2(p, seed); }

vec2 AtlasUv(int layer, vec2 p, float lod) {
  float texel = exp2(lod) / float(textureSize(layer_color, 0).x);
  vec2 corner = vec2(float(layer & 1), float(layer >> 1)) * 0.5;
  return corner + 0.25 * texel + fract(p) * (0.5 - 0.5 * texel);
}

struct Sample {
  vec3 color;
  vec2 slope;
  // Occlusion, roughness and height.
  vec3 surface;
};

Sample ReadLayer(int layer, vec2 p, float lod) {
  HexTiles tiles = MakeHexTiles(p + float(layer) * vec2(0.37, 0.71),
                                ground.options.z);
  vec3 color[3], surface[3];
  vec2 uv[3];
  for (int i = 0; i < 3; i++) {
    uv[i] = AtlasUv(layer, tiles.uv[i], lod);
    color[i] = textureLod(layer_color, uv[i], lod).rgb;
    surface[i] = textureLod(layer_surface, uv[i], lod).rgb;
  }
  vec3 w = HexWeights(tiles, vec3(surface[0].b, surface[1].b, surface[2].b));
  // Blending samples takes contrast away, which is put back about the mean.
  float contrast = inversesqrt(dot(w, w));
  float flat_lod = log2(float(textureSize(layer_color, 0).x) * 0.5);
  vec2 middle = AtlasUv(layer, vec2(0.5), flat_lod);
  vec3 mean_color = textureLod(layer_color, middle, flat_lod).rgb;
  vec3 mean_surface = textureLod(layer_surface, middle, flat_lod).rgb;

  Sample s;
  s.color = vec3(0.0);
  s.surface = vec3(0.0);
  s.slope = vec2(0.0);
  for (int i = 0; i < 3; i++) {
    s.color += w[i] * color[i];
    s.surface += w[i] * surface[i];
    s.slope += w[i] * HexSlope(textureLod(layer_normal, uv[i], lod).rg * 2.0 -
                                   1.0, tiles.turn[i]);
  }
  s.color = clamp(mean_color + (s.color - mean_color) * contrast, 0.0, 1.0);
  s.surface =
      clamp(mean_surface + (s.surface - mean_surface) * contrast, 0.0, 1.0);
  s.slope *= contrast;
  return s;
}

void main() {
  highp vec2 p = VirtualTexturePosition();
  float texel = VirtualTextureTexelSize();

  // --- How much of each layer -------------------------------------------------
  // The edges between them wander, so that the cells do not show.
  vec2 wander = 1.1 * vec2(Noise(p * 0.17 + 3.7, 3), Noise(p * 0.17 - 11.2, 5)) +
                0.16 * vec2(Noise(p * 0.8 + 1.3, 2), Noise(p * 0.8 - 7.9, 4));
  vec2 cell_uv =
      ((p + wander - ground.site.xy) / ground.site.z + 0.5) / ground.site.w;
  vec4 share = texture(layer_shares, cell_uv);
  share = pow(share, vec4(1.5));
  share /= max(dot(share, vec4(1.0)), 1e-6);

  // --- The sides it is laid on from -------------------------------------------
  vec4 lie = texture(surface, ((p - ground.site.xy) / ground.site.z + 0.5) /
                                  ground.site.w);
  vec3 n = normalize(lie.xyz);
  vec3 side = pow(abs(n), vec3(8.0));
  side = max(side / (side.x + side.y + side.z) - 0.03, 0.0);
  side /= side.x + side.y + side.z;
  vec2 plane[3];
  plane[0] = p;
  plane[1] = vec2(p.y, lie.w);
  plane[2] = vec2(p.x, lie.w);
  float plane_share[3];
  plane_share[0] = side.y;
  plane_share[1] = side.x;
  plane_share[2] = side.z;
  // How much of the slope a texel covers.
  float covered = texel / sqrt(max(n.y, 0.1));
  float layer_size = float(textureSize(layer_color, 0).x) * 0.5;

  // --- The layers -------------------------------------------------------------
  Sample layers[4];
  float highest = 0.0;
  vec4 bid = vec4(0.0);
  for (int i = 0; i < 4; i++) {
    layers[i].color = vec3(0.0);
    layers[i].slope = vec2(0.0);
    layers[i].surface = vec3(0.0);
    if (share[i] < 0.004) continue;
    float lod =
        clamp(log2(covered * layer_size / ground.tiling[i]), 0.0, 9.0);
    for (int k = 0; k < 3; k++) {
      if (plane_share[k] <= 0.0) continue;
      Sample s = ReadLayer(i, plane[k] / ground.tiling[i], lod);
      layers[i].color += plane_share[k] * s.color;
      layers[i].slope += plane_share[k] * s.slope;
      layers[i].surface += plane_share[k] * s.surface;
    }
    bid[i] = (layers[i].surface.b + 0.05) * share[i];
    highest = max(highest, bid[i]);
  }
  vec4 blend = max(bid - (highest - ground.contrast), 0.0);
  blend = mix(share, blend / max(dot(blend, vec4(1.0)), 1e-6), 0.7);

  vec3 color = vec3(0.0);
  vec2 slope = vec2(0.0);
  float roughness = 0.0, height = 0.0;
  for (int i = 0; i < 4; i++) {
    vec3 own = ToLinear(layers[i].color) * ground.tint[i].rgb *
               mix(1.0, layers[i].surface.r, 0.75);
    color += blend[i] * own;
    slope += blend[i] * layers[i].slope;
    roughness += blend[i] * layers[i].surface.g;
    height +=
        blend[i] * (layers[i].surface.b - 0.5) * ground.displacement[i];
  }

  // --- Broad variation --------------------------------------------------------
  color *= 1.0 + ground.options.y * Noise(p / ground.options.x, 7);
  float far = smoothstep(0.6, 6.0, texel);
  color *= 1.0 + 0.22 * far *
                     (0.6 * Noise(p / 180.0 + 3.7, 14) +
                      0.4 * Noise(p / 520.0 - 9.1, 15));

  // --- The ripples ------------------------------------------------------------
  // Their hollows are in shade and hold the darker, coarser grains. The normal
  // comes with the displaced triangles.
  // From afar its repeat would show.
  float is_sand =
      (blend.z + 0.5 * blend.w) * (1.0 - smoothstep(0.05, 0.4, texel));
  float ripple = textureLod(sand_relief, p / ground.sand.x,
                            log2(texel / ground.sand.x *
                                 float(textureSize(sand_relief, 0).x))).r;
  color *= mix(1.0, 0.55 + 0.9 * ripple, is_sand);

  // --- The meadow -------------------------------------------------------------
  float clumps = 0.5 + 0.5 * (0.3 * Noise(p * 0.37 + 17.0, 4) +
                              0.7 * Noise(p * 0.071 - 5.0, 6));
  float grass = clamp(texture(growth, cell_uv).r * ground.meadow.a *
                          (0.7 + 0.6 * clumps), 0.0, 1.0);
  color = mix(color, ground.meadow.rgb * (0.88 + 0.24 * clumps), grass);
  roughness = mix(roughness, 0.95, grass);

  if (VirtualTextureLayer() == 0) {
    frag_color = vec4(ToSrgb(clamp(color * 0.5, 0.0, 1.0)),
                      clamp(0.5 + height / ground.options.w, 0.0, 1.0));
  } else {
    // The maps' green points up the picture, against z.
    frag_color = vec4(slope * vec2(0.5, -0.5) + 0.5, roughness, 1.0);
  }
}
