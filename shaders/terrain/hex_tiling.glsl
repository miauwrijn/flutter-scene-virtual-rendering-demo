// Hides the repeat of a tiled texture: three samples, each shifted and turned
// at random, blended over a grid of hexagons. After Mikkelsen, "Practical
// Real-Time Hex-Tiling" (JCGT, 2022). The caller reads the samples itself.

#ifndef HEX_TILING_GLSL_
#define HEX_TILING_GLSL_

struct HexTiles {
  // Where to sample, one texture repeat being 1.
  vec2 uv[3];
  // The turn of each sample as cosine and sine.
  vec2 turn[3];
  vec3 weight;
};

int HexMix(int n) { return ((34 * n + 1) * n) % 289; }

// Three values from 0 to 1. In whole numbers, as SandRelief
// (lib/terrain/sand_relief.dart) has to find the same ones. With [repeats]
// above 0 the layout repeats after that many of the texture, an even number.
vec3 HexHash(vec2 corner, float repeats) {
  if (repeats > 0.0) {
    float around = floor((corner.y + 0.5) / (4.0 * repeats));
    corner += vec2(2.0, -4.0) * repeats * around;
    float wide = 3.5 * repeats;
    corner.x -= wide * floor((corner.x + 0.5) / wide);
  }
  ivec2 at = ivec2(corner - 289.0 * floor((corner + 0.5) / 289.0));
  int a = HexMix(HexMix(at.x) + at.y);
  int b = HexMix(a);
  return vec3(a, b, HexMix(b)) / 289.0;
}

// [rotation] is the largest turn, 1 being half a circle.
HexTiles MakeHexTiles(vec2 uv, float rotation, float repeats) {
  // Hexagons a hundredth narrower than regular, so that whole ones fit.
  vec2 skewed = vec2(3.5 * uv.x - 2.0 * uv.y, 4.0 * uv.y);
  vec2 cell = floor(skewed);
  vec2 f = skewed - cell;
  float rest = 1.0 - f.x - f.y;
  float s = rest < 0.0 ? 1.0 : 0.0;
  float side = 2.0 * s - 1.0;
  HexTiles tiles;
  tiles.weight = vec3(-rest * side, s - f.y * side, s - f.x * side);
  vec2 corner[3];
  corner[0] = cell + vec2(s, s);
  corner[1] = cell + vec2(s, 1.0 - s);
  corner[2] = cell + vec2(1.0 - s, s);
  for (int i = 0; i < 3; i++) {
    vec3 random = HexHash(corner[i], repeats);
    float angle = (random.z * 2.0 - 1.0) * 3.14159265 * rotation;
    vec2 turn = vec2(cos(angle), sin(angle));
    vec2 center = vec2((corner[i].x + 0.5 * corner[i].y) / 3.5,
                       corner[i].y * 0.25);
    vec2 d = uv - center;
    tiles.uv[i] = vec2(turn.x * d.x - turn.y * d.y, turn.y * d.x + turn.x * d.y) +
                  center + random.xy;
    tiles.turn[i] = turn;
  }
  return tiles;
}

// Sharpens the weights and favors the higher sample at a seam.
vec3 HexWeights(HexTiles tiles, vec3 heights) {
  vec3 w = tiles.weight * tiles.weight;
  w = w * w * w * tiles.weight * mix(vec3(1.0), max(heights, 1e-3), 0.6);
  return w / max(w.x + w.y + w.z, 1e-6);
}

// Turns the slope of a sampled normal back.
vec2 HexSlope(vec2 slope, vec2 turn) {
  return vec2(turn.x * slope.x + turn.y * slope.y,
              turn.x * slope.y - turn.y * slope.x);
}

#endif  // HEX_TILING_GLSL_
