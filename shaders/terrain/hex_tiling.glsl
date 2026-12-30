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

vec2 HexHash(vec2 p) {
  vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
  q += dot(q, q.yzx + 33.33);
  return fract((q.xx + q.yz) * q.zy);
}

// [rotation] is the largest turn, 1 being half a circle.
HexTiles MakeHexTiles(vec2 uv, float rotation) {
  const float scale = 3.4641016;
  vec2 st = uv * scale;
  vec2 skewed = vec2(st.x - 0.57735027 * st.y, 1.15470054 * st.y);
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
    float angle = (HexHash(corner[i].yx + vec2(17.5, 91.5)).x * 2.0 - 1.0) *
                  3.14159265 * rotation;
    vec2 turn = vec2(cos(angle), sin(angle));
    vec2 center = vec2(corner[i].x + 0.5 * corner[i].y,
                       0.8660254 * corner[i].y) / scale;
    vec2 d = uv - center;
    tiles.uv[i] = vec2(turn.x * d.x - turn.y * d.y, turn.y * d.x + turn.x * d.y) +
                  center + HexHash(corner[i] + 0.5);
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
