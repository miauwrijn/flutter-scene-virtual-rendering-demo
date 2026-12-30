// Where there is cloud, seen from above, and how high it towers. cloud_map.frag
// draws it into a map, as working it out at each step of the march took most of
// its time.

#include <sky/lattice.glsl>

// cloud_lattice.frag's numbers. Past its edge they repeat.
uniform highp sampler2D cloud_lattice;

// How fast the billows rise, metres a second.
const float kChurn = 1.6;
float ValueNoise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  vec2 size = vec2(textureSize(cloud_lattice, 0));
  vec4 n = texelFetch(cloud_lattice, ivec2(mod(i + kLatticeOrigin, size)), 0);
  vec2 row = mix(n.xz, n.yw, f.x);
  return mix(row.x, row.y, f.y);
}

// How large clouds grow over [drifted], from 0 to 1 over several kilometres.
float CloudRegion(vec2 drifted) {
  vec2 p = drifted / (sky.cloud_motion.z * 2.7) +
           vec2(15.0, 0.2);
  return clamp(
      (ValueNoise(p) * 0.7 + ValueNoise(p * 2.3 + 5.2) * 0.3 - 0.2) / 0.6, 0.0,
      1.0);
}

float CloudCoverage(vec2 drifted, float region) {
  vec2 p = drifted / sky.cloud_motion.z + vec2(17.1, 7.3);
  // The finer octaves slide past the coarse one, so that patches grow, split
  // and close while they drift.
  float slide = sky.cloud_motion.w * kChurn / sky.cloud_motion.z;
  float sum = 0.046875, amplitude = 0.5;
  for (int i = 0; i < 3; i++) {
    vec2 way = i == 0 ? vec2(0.0) : i == 1 ? vec2(0.8, -0.6) : vec2(-1.9, 1.1);
    sum += ValueNoise(p + way * slide) * amplitude;
    p = mat2(1.6, 1.2, -1.2, 1.6) * p + vec2(3.1, 1.7);
    amplitude *= 0.5;
  }
  float edge = 1.0 - sky.cloud.x - (region - 0.5) * 0.24;
  return smoothstep(edge - 0.06, edge + 0.22, sum / 0.96875);
}

// The cover and the reach of the clouds at [drifted], a place in the world less
// the wind's drift.
vec2 CloudShape(vec2 drifted) {
  float region = CloudRegion(drifted);
  return vec2(CloudCoverage(drifted, region),
              mix(0.36, 1.0, pow(region, 1.6)));
}

uniform CloudMapInfo {
  // The middle of the map, less the wind's drift, and its width (m).
  vec4 place;
}
cloud_map_info;
