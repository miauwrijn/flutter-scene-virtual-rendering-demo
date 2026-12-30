// The clear sky over the horizon in one small table, after the sky view of
// Hillaire (2020). The sky is the same on both sides of the sun, so across is the
// turn away from it. Up is the height, finest at the horizon.

vec2 AirTableAt(vec3 d) {
  vec2 sun = sky.sun.xz / max(length(sky.sun.xz), 1.0e-5);
  vec2 way = d.xz / max(length(d.xz), 1.0e-5);
  return vec2(acos(clamp(dot(way, sun), -1.0, 1.0)) / kPi,
              sqrt(asin(clamp(d.y, 0.0, 1.0)) / (0.5 * kPi)));
}

vec3 AirTableDirection(vec2 at) {
  vec2 sun = sky.sun.xz / max(length(sky.sun.xz), 1.0e-5);
  float turn = at.x * kPi, height = at.y * at.y * 0.5 * kPi;
  vec2 way = sun * cos(turn) + vec2(-sun.y, sun.x) * sin(turn);
  return vec3(way.x * cos(height), sin(height), way.y * cos(height));
}
