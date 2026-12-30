// The sea's waves: wind waves over open water, and the surf on a beach from
// where a wave stands up in the shallows to where its wash drains off the sand.
// The water and the ground run it on the same clock, so the wash on the sand is
// the wave that just broke in the water.

#ifndef SURF_GLSL_
#define SURF_GLSL_

// Seconds between waves.
const float kSurfPeriod = 5.5;
// The fall of the beach the waves are timed for.
const float kSurfSlope = 0.16;

float SurfHash(vec2 p) {
  // Without a sine, as the sea asks for dozens of these a pixel.
  vec3 q = fract(p.xyx * 0.1031);
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

float SurfNoise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(
      mix(SurfHash(i), SurfHash(i + vec2(1.0, 0.0)), f.x),
      mix(SurfHash(i + vec2(0.0, 1.0)), SurfHash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Height and slope along x and z of the wind's waves at [p] after [t] seconds.
// A wave too short to show at [resolution] metres is left out.
vec3 WindWaves(vec2 p, float t, float resolution) {
  // Direction, length and height.
  vec4 waves[9];
  waves[0] = vec4(0.940, 0.341, 13.7, 0.085);
  waves[1] = vec4(0.766, -0.643, 8.9, 0.062);
  waves[2] = vec4(0.995, -0.105, 5.6, 0.045);
  waves[3] = vec4(0.602, 0.799, 3.4, 0.028);
  waves[4] = vec4(0.326, -0.945, 2.1, 0.016);
  waves[5] = vec4(0.940, 0.341, 3.7, 0.012);
  waves[6] = vec4(-0.522, 0.853, 2.3, 0.008);
  waves[7] = vec4(0.310, -0.951, 1.6, 0.005);
  waves[8] = vec4(-0.871, -0.491, 1.1, 0.003);
  // Bent by a slow field, or the crests are straight lines.
  p += 2.2 * vec2(SurfNoise(p * 0.06), SurfNoise(p * 0.06 + 31.0));
  vec3 sum = vec3(0.0);
  for (int i = 0; i < 9; i++) {
    float k = 6.2831853 / waves[i].z;
    float a = waves[i].w *
              (1.0 - smoothstep(0.12, 0.35, resolution / waves[i].z));
    if (a <= 0.0) continue;
    float phase =
        k * dot(waves[i].xy, p) - sqrt(9.81 * k) * t + float(i) * 1.7;
    // Sharper on top than below.
    float e = exp(0.9 * (sin(phase) - 1.0));
    sum.x += a * (2.0 * e - 0.9);
    sum.yz += waves[i].xy * (a * 1.8 * k * e * cos(phase));
  }
  return sum;
}

// How much room those waves have over [depth] metres of water. [open] is 1 at
// sea and 0 inside a lagoon.
float WaveRoom(float depth, float open) {
  return smoothstep(0.3, 2.6, depth) * mix(0.12, 1.0, open);
}

// The breaker at [p] over [depth] metres: x its phase, 0 as the crest passes,
// y its number. Crests follow the depth, as they do on a beach.
vec2 SurfPhase(vec2 p, float depth, float t) {
  float travel = 2.0 / kSurfSlope * sqrt(max(depth, 0.0) / 9.81);
  float along = SurfNoise(p * 0.031) * 0.9 + SurfNoise(p * 0.11 + 7.0) * 0.16;
  float phase = (t + travel) / kSurfPeriod + along;
  float n = floor(phase + 0.5);
  return vec2(phase - n, mod(n, 64.0));
}

// How strong wave [n] is at [p]. Waves break in stretches with calm between.
float SurfStrength(vec2 p, float n) {
  float a = SurfNoise(p * 0.055 + n * vec2(17.3, 9.1));
  float b = SurfNoise(p * 0.19 + n * vec2(3.7, 23.9));
  return smoothstep(0.44, 0.82, a * 0.8 + b * 0.2);
}

float SurfHeight(float phase, float strength, float depth) {
  float top = min(0.55, 0.75 * max(depth, 0.0)) * smoothstep(4.0, 1.1, depth) *
              (0.12 + 0.88 * strength);
  float w = phase < 0.0 ? phase / 0.035 : phase / 0.1;
  return top * exp(-w * w);
}

// The change of SurfHeight with the depth.
float SurfSteepness(float phase, float strength, float depth) {
  float w = phase < 0.0 ? 0.035 : 0.1;
  return SurfHeight(phase, strength, depth) * (-2.0 * phase / (w * w)) /
         (kSurfSlope * kSurfPeriod * sqrt(9.81 * max(depth, 0.05)));
}

// How thick the foam of a wave lies, from 0 to 1.
float SurfFoam(float phase, float strength) {
  float behind = max(phase, 0.0);
  return strength * smoothstep(-0.03, 0.0, phase) *
         max(exp(-behind * 16.0), 0.62 * exp(-behind * 4.5));
}

// The pattern of foam: torn strands with holes between.
float FoamPattern(vec2 p) {
  vec2 q = p + 0.55 * vec2(SurfNoise(p * 1.1), SurfNoise(p * 1.1 + 9.0));
  float a = 1.0 - abs(2.0 * SurfNoise(q * 1.5) - 1.0);
  float b = 1.0 - abs(2.0 * SurfNoise(q * 3.9 + 5.0) - 1.0);
  return a * 0.46 + b * 0.34 + SurfNoise(q * 13.0) * 0.2;
}

// How much [thickness] of foam covers. Past a [pixel] of a metre, its mean.
float FoamCover(float thickness, float pattern, float pixel) {
  float strands = smoothstep(1.0 - thickness, 1.3 - thickness, pattern);
  return mix(strands, thickness * thickness, smoothstep(0.25, 1.2, pixel)) *
         smoothstep(0.0, 0.08, thickness);
}

// Waves spilling here and there on open water.
float Whitecaps(vec2 p, float t) {
  vec2 wind = vec2(0.940, 0.341);
  vec2 q = vec2(dot(p, vec2(-wind.y, wind.x)), dot(p, wind) - 1.3 * t);
  float n = SurfNoise(vec2(q.x * 0.055, q.y * 0.2)) * 0.62 +
            SurfNoise(vec2(q.x * 0.21, q.y * 0.55) + 13.0) * 0.38;
  float life = SurfNoise(p * 0.023 + vec2(t * 0.09, 4.0));
  return 0.75 * smoothstep(0.71, 0.89, n) * smoothstep(0.44, 0.69, life);
}

// How high the wash of a wave stands over the sea at [c] from 0 to 1 after its
// crest came in. It rushes up to [run_up] at most and drains slowly.
float WashHeight(float c, float strength, float run_up) {
  float top = run_up * (0.3 + 0.7 * strength);
  return c < 0.22 ? top * sin(c / 0.22 * 1.5707963)
                  : top * pow(1.0 - (c - 0.22) / 0.78, 1.6);
}

#endif  // SURF_GLSL_
