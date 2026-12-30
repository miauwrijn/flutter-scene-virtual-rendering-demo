// Smooth noise from 0 to 1 with a cell a unit.

#ifndef GRAIN_GLSL_
#define GRAIN_GLSL_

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

#endif  // GRAIN_GLSL_
