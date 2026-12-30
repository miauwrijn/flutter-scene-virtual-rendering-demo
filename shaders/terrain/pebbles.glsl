// Loose pebbles and bits of shell on the ground: flattened ellipsoids, half
// sunk, that the eye's ray is tested against. They stand up, hide what is behind
// them and shift as the eye moves, without a triangle.

#ifndef PEBBLES_GLSL_
#define PEBBLES_GLSL_

#include <terrain/grain.glsl>

struct Pebble {
  vec3 color;
  // The slope of its normal along x and z.
  vec2 slope;
  // How much of the pixel it covers.
  float cover;
  // The light it leaves the ground beside it.
  float light;
};

// The topmost pebble at [p], one to a cell of [size] metres at most. The ray
// moves by [lean] over the ground for each metre up. [many] is the share of
// cells with one, [pixel] the metres a pixel covers.
Pebble FindPebble(vec2 p, vec2 lean, float size, float many, float pixel) {
  Pebble found;
  found.color = vec3(0.0);
  found.slope = vec2(0.0);
  found.cover = 0.0;
  found.light = 1.0;
  float top = 0.0;
  // Around where the ray is at half a pebble's height.
  vec2 home = floor((p + lean * 0.1 * size) / size);
  for (int k = 0; k < 9; k++) {
    vec2 cell = home + vec2(float(k % 3), float(k / 3)) - 1.0;
    if (GrainHash(cell + 11.0) >= many) continue;
    float r1 = GrainHash(cell + 37.0), r2 = GrainHash(cell + 59.0);
    float r3 = GrainHash(cell + 83.0), r4 = GrainHash(cell + 131.0);
    // Most are small.
    float radius = size * (0.12 + 0.24 * r1 * r1);
    vec3 radii = radius * vec3(1.0, 0.6 + 0.35 * r2, 0.4 + 0.3 * r3);
    vec2 center = (cell + 0.5 + (vec2(r2, r3) - 0.5) * 0.6) * size;
    float angle = r4 * 6.2831853;
    float c = cos(angle), s = sin(angle);
    mat2 turn = mat2(c, -s, s, c);
    vec2 from = turn * (p - center);
    float foot = length(from / radii.xy);
    found.light = min(found.light, mix(0.45, 1.0, smoothstep(0.8, 1.7, foot)));
    // The ray in the space where the pebble is a ball.
    vec3 start = vec3(from, radii.z * 0.35 * r4) / radii;
    vec3 along = vec3(turn * lean, 1.0) / radii;
    float qa = dot(along, along), qb = dot(start, along);
    float inside = qb * qb - qa * (dot(start, start) - 1.0);
    if (inside <= 0.0) continue;
    float height = (sqrt(inside) - qb) / qa;
    if (height <= top) continue;
    top = height;
    vec3 normal = normalize((start + height * along) / radii);
    found.slope = normal.xy * turn;
    found.cover =
        clamp(sqrt(inside / qa) * 0.7 / max(pixel, 1e-5), 0.0, 1.0) *
        clamp(height / max(0.15 * radii.z, pixel * 0.5), 0.0, 1.0);
    // Grey, brown and dark stones, and a few pale shells.
    found.color = r3 > 0.82  ? vec3(0.62, 0.56, 0.48)
                  : r3 > 0.5 ? vec3(0.27, 0.24, 0.21)
                  : r3 > 0.2 ? vec3(0.23, 0.15, 0.1)
                             : vec3(0.09, 0.09, 0.095);
    found.color *= 0.75 + 0.5 * r1;
  }
  return found;
}

#endif  // PEBBLES_GLSL_
