// Cumulus as a slab of cloud marched along the eye's ray, after Schneider
// (2015) and Hillaire (2016). A flat pattern says where there is cloud and how
// high it towers, Perlin-Worley noise bulges that into billows and cuts lobes
// out of its skin. A short march toward the sun lights it.
// Positions are metres in the world.

// 64 slices of 64 by 64 texels, each with a border, 8 to a row
// (lib/sky/cloud_noise.dart).
uniform sampler2D cloud_noise;

#include <sky/cloud_shape.glsl>

// cloud_map.frag's picture.
uniform highp sampler2D cloud_map;

// Extinction per metre inside a cloud.
const float kCloudExtinction = 0.06;

vec4 VolumeNoise(vec3 p) {
  p = fract(p);
  float z = p.z * 64.0 - 0.5;
  float slice = floor(z);
  float s0 = mod(slice + 64.0, 64.0), s1 = mod(slice + 65.0, 64.0);
  vec2 within = (p.xy * 64.0 + 1.0) / 528.0;
  vec2 uv0 = vec2(mod(s0, 8.0), floor(s0 / 8.0)) / 8.0 + within;
  vec2 uv1 = vec2(mod(s1, 8.0), floor(s1 / 8.0)) / 8.0 + within;
  return mix(textureLod(cloud_noise, uv0, 0.0),
             textureLod(cloud_noise, uv1, 0.0), z - slice);
}

vec2 CloudShapeAt(vec2 xz) {
  vec2 drifted = xz - sky.cloud_motion.xy;
  vec2 uv = (drifted - cloud_map_info.place.xy) / cloud_map_info.place.z + 0.5;
  if (any(greaterThan(abs(uv - 0.5), vec2(0.499)))) return CloudShape(drifted);
  return textureLod(cloud_map, uv, 0.0).rg;
}

// How deep inside a cloud [p] is: 0 at its skin, negative outside. A cumulus
// has a flat base and is narrower the higher it goes.
float CloudDepth(vec3 p) {
  float h = (p.y - sky.cloud.z) / sky.cloud.w;
  if (h <= 0.0 || h >= 1.0) return -1.0;
  vec2 shape = CloudShapeAt(p.xz);
  float coverage = shape.x, reach = shape.y;
  if (coverage <= 0.001) return -1.0;
  float depth = coverage - mix(0.16, 1.1, pow(h / reach, 1.35));
  if (depth < -0.45) return depth;
  float rise = sky.cloud_motion.w * kChurn;
  vec4 n = VolumeNoise(vec3(p.xz - sky.cloud_motion.xy, (p.y - rise) * 1.15) /
                       (sky.cloud_motion.z * 0.85));
  float billow = (n.r - 0.55) * 0.9 + (n.g - 0.5) * 0.68;
  depth += billow * mix(0.5, 1.0, smoothstep(0.02, 0.25, h)) *
           smoothstep(-0.3, 0.1, depth);
  float base = 0.02 + 0.13 * n.r * n.r + 0.05 * (1.0 - n.g);
  return min(depth, (h - base) * 5.0);
}

float CloudDensity(vec3 p, bool has_lobes) {
  float depth = CloudDepth(p);
  if (depth <= 0.0) return 0.0;
  float h = (p.y - sky.cloud.z) / sky.cloud.w;
  if (has_lobes && depth < 0.4) {
    vec3 q = vec3(p.xz - sky.cloud_motion.xy,
                  p.y - sky.cloud_motion.w * kChurn * 1.5) /
             (sky.cloud_motion.z * 0.21);
    vec4 bend = VolumeNoise(q * 0.37 + 0.31);
    vec4 n = VolumeNoise(q + (bend.rgb - 0.5) * 0.35);
    float lobes = n.r * 0.35 + n.g * 0.4 + n.b * 0.25;
    // Round lobes on the crown, torn threads at the base.
    float cut = mix(lobes, 1.0 - lobes, smoothstep(0.08, 0.3, h));
    depth -= cut * 0.62 * (1.0 - depth / 0.4);
  }
  return smoothstep(0.0, mix(0.45, 0.24, smoothstep(0.05, 0.4, h)), depth);
}

float CloudBetweenSun(vec3 p, int steps) {
  float sum = 0.0;
  float stride = sky.cloud.w / 50.0;
  for (int i = 0; i < 8; i++) {
    if (i >= steps) break;
    p += sky.sun.xyz * stride * 0.5;
    sum += CloudDensity(p, false) * kCloudExtinction * stride;
    p += sky.sun.xyz * stride * 0.5;
    stride *= 1.9;
  }
  return sum;
}

// The light of the clouds along [d] up to [farthest] metres, and in alpha how
// much they hide.
vec4 Clouds(vec3 eye, vec3 d, float farthest, float jitter) {
  float bottom = sky.cloud.z, thickness = sky.cloud.w;
  float steepness = abs(d.y) < 0.002 ? 0.002 : d.y;
  float a = (bottom - eye.y) / steepness;
  float b = (bottom + thickness - eye.y) / steepness;
  float from = max(min(a, b), 0.0);
  float to = min(min(max(a, b), from + 16000.0), farthest);
  if (to <= from || from > 90000.0) return vec4(0.0);

  int steps = int(sky.quality.x), sun_steps = int(sky.quality.y);
  float nu = dot(d, sky.sun.xyz);
  float phase = mix(HenyeyGreenstein(nu, 0.8), HenyeyGreenstein(nu, -0.25),
                    0.25) * 4.0 * kPi;
  float r = kGround + (bottom + 0.5 * thickness) * 0.001;
  vec3 sunlight = sky.sun.w * SunReaching(r, sky.sun.y);
  vec3 skylight = sky.sun.w * ScatteredTwice(r, sky.sun.y) * 3.5;
  float albedo = 0.9 * exp(-2.5 * max(sky.cloud.y - 0.5, 0.0));

  // Long strides through clear air and short ones inside a cloud. Both grow
  // with the distance, as a pixel does.
  float stride_min = max(thickness / 14.0,
                         min((to - from) / float(steps), thickness / 8.0));
  float stride = max(stride_min, from * 0.035);
  float t = from + jitter * stride;
  bool is_inside = false;
  float clear_for = 0.0;
  vec3 light = vec3(0.0);
  float left = 1.0;
  for (int i = 0; i < 160; i++) {
    if (i >= steps * 5 || left < 0.03 || t >= to) break;
    float dt = max(thickness / 80.0, t * 0.006);
    stride = max(stride_min, t * 0.035);
    vec3 p = eye + d * t;
    if (!is_inside) {
      if (CloudDepth(p) <= -0.12) {
        t += stride;
        continue;
      }
      // Back up and walk in slowly.
      is_inside = true;
      clear_for = 0.0;
      t = max(t - stride * 0.8, from + jitter * dt);
      p = eye + d * t;
    }
    float density = CloudDensity(p, true);
    if (density <= 0.001) {
      clear_for += dt;
      if (clear_for > stride * 1.2) is_inside = false;
      t += dt * 1.5;
      continue;
    }
    clear_for = 0.0;
    float shade = CloudBetweenSun(p, left < 0.35 ? sun_steps - 2 : sun_steps);
    // Octaves of multiple scattering, each less dimmed and less forward.
    float scattered = 0.0;
    vec3 octave = vec3(1.0);
    for (int o = 0; o < 4; o++) {
      scattered += octave.x * exp(-shade * octave.y) * mix(1.0, phase, octave.z);
      octave *= vec3(0.55, 0.3, 0.5);
    }
    float powder = mix(0.55, 1.0, smoothstep(0.0, 1.0, density));
    float h = (p.y - bottom) / thickness;
    vec3 source = sunlight * scattered * powder * albedo * 0.42 +
                  skylight * mix(0.22, 1.0, smoothstep(0.0, 0.7, h));
    float through = exp(-density * kCloudExtinction * dt);
    light += left * source * (1.0 - through);
    left *= through;
    t += dt;
  }
  // Far clouds sink into the haze.
  float shown = exp(-from / 35000.0) * smoothstep(90000.0, 40000.0, from);
  return vec4(light, 1.0 - left) * shown;
}
