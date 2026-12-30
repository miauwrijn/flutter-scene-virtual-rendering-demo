// The web of light that ripples focus on the bed: the edges between the cells
// of two moving Voronoi patterns.

vec2 CausticHash(vec2 p) {
  p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
  return fract(sin(p) * 43758.5453);
}

// The lines at three points close together, [apart] on either side of [p], whose
// cells are the same. Only the distances differ, and the cells are what takes
// time.
vec3 CausticLines(vec2 p, vec2 apart, float t, float width, float detail) {
  vec2 cell = floor(p), f = p - cell;
  vec3 nearest = vec3(64.0), second = vec3(64.0);
  for (int y = -1; y <= 1; y++) {
    for (int x = -1; x <= 1; x++) {
      vec2 o = vec2(float(x), float(y));
      vec2 way = o + 0.5 +
                 0.45 * sin(t + 6.2831853 * CausticHash(cell + o)) - f;
      vec3 dx = way.x - apart.x * vec3(1.0, 0.0, -1.0);
      vec3 dy = way.y - apart.y * vec3(1.0, 0.0, -1.0);
      vec3 d = dx * dx + dy * dy;
      second = min(second, max(nearest, d));
      nearest = min(nearest, d);
    }
  }
  vec3 line = 1.0 - smoothstep(vec3(0.0), vec3(width),
                               sqrt(second) - sqrt(nearest));
  return mix(vec3(0.08), line * line * line, detail);
}

// [detail] is 0 where a pixel covers the pattern, which leaves its mean.
vec3 Caustics(vec2 p, float t, float detail) {
  vec3 a = vec3(0.08), b = vec3(0.08);
  // Where a pixel covers the pattern only its mean is left.
  if (detail > 0.0) {
    // The colors part a little, as light does in water.
    vec2 apart = vec2(0.006, 0.004);
    a = CausticLines(p, apart, t, 0.075, detail);
    b = CausticLines(p * 1.37 + vec2(3.1, 7.7), apart * 1.37,
                      t * 1.31 + 1.7, 0.1, detail);
  }
  return a * 0.8 + a * b * 2.2 + b * 0.25;
}
