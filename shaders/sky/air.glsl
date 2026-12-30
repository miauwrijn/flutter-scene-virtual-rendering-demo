// The Earth's atmosphere after Hillaire (2020). Two tables made in
// lib/sky/atmosphere.dart hold the costly parts: the sunlight that
// reaches a point, and the light scattered more than once. The constants are
// those of that file. Heights are kilometres, directions have +Y up.

const float kPi = 3.14159265359;
const float kGround = 6360.0;
const float kTop = 6460.0;
const vec3 kRayleigh = vec3(5.802e-3, 13.558e-3, 33.1e-3);
const float kRayleighHeight = 8.0;
const float kMieScatter = 3.996e-3;
const float kMieExtinct = 4.440e-3;
const float kMieHeight = 1.2;
const float kMieForward = 0.8;
const vec3 kOzone = vec3(0.650e-3, 1.881e-3, 0.085e-3);
// The eye stands this far over the ground, near enough for any view here.
const float kEyeRadius = kGround + 0.1;

uniform sampler2D transmittance_table;
uniform sampler2D multiple_scattering_table;

// Sky.update in lib/sky/sky.dart.
uniform SkyInfo {
  // xyz toward the sun, w its illuminance above the air.
  vec4 sun;
  // Cover, density, height of the base and depth of the layer (m).
  vec4 cloud;
  // Wind drift in x and z (m), size of the noise (m), seconds.
  vec4 cloud_motion;
  // Steps along the eye's ray and toward the sun, haze, 1 to draw clouds.
  vec4 quality;
}
sky;

float DistanceToTop(float r, float mu) {
  float disc = r * r * (mu * mu - 1.0) + kTop * kTop;
  return max(0.0, -r * mu + sqrt(max(disc, 0.0)));
}

// Negative when the ray misses the ground.
float DistanceToGround(float r, float mu) {
  float disc = r * r * (mu * mu - 1.0) + kGround * kGround;
  if (mu >= 0.0 || disc < 0.0) return -1.0;
  return max(0.0, -r * mu - sqrt(disc));
}

vec3 SunReaching(float r, float mu) {
  float h = sqrt(kTop * kTop - kGround * kGround);
  float rho = sqrt(max(0.0, r * r - kGround * kGround));
  float shortest = kTop - r, longest = rho + h;
  vec2 uv = vec2((DistanceToTop(r, mu) - shortest) / (longest - shortest),
                 rho / h);
  vec2 inset = vec2(0.5 / 256.0, 0.5 / 64.0);
  float horizon = -sqrt(max(0.0, 1.0 - kGround * kGround / (r * r)));
  return texture(transmittance_table, clamp(uv, inset, 1.0 - inset)).rgb *
         smoothstep(horizon - 0.004, horizon + 0.004, mu);
}

vec3 ScatteredTwice(float r, float mu) {
  vec2 uv = vec2(mu * 0.5 + 0.5, (r - kGround) / (kTop - kGround));
  return texture(multiple_scattering_table,
                 clamp(uv, vec2(0.5 / 32.0), vec2(1.0 - 0.5 / 32.0))).rgb;
}

float RayleighPhase(float nu) { return 3.0 / (16.0 * kPi) * (1.0 + nu * nu); }

float HenyeyGreenstein(float nu, float g) {
  float g2 = g * g;
  return (1.0 - g2) / (4.0 * kPi * pow(1.0 + g2 - 2.0 * g * nu, 1.5));
}

// Cornette-Shanks.
float MiePhase(float nu, float g) {
  float g2 = g * g;
  return 3.0 / (8.0 * kPi) * ((1.0 - g2) * (1.0 + nu * nu)) /
         ((2.0 + g2) * pow(1.0 + g2 - 2.0 * g * nu, 1.5));
}

// The air's light along [d] from the eye over [length_km]. [left] is
// multiplied by the light the air lets through.
vec3 AirLight(vec3 d, float length_km, inout vec3 left) {
  const int steps = 28;
  vec3 to_sun = sky.sun.xyz;
  float nu = dot(d, to_sun);
  float rayleigh = RayleighPhase(nu), mie = MiePhase(nu, kMieForward);
  vec3 light = vec3(0.0);
  float before = 0.0;
  for (int i = 0; i < steps; i++) {
    // Shorter steps near the eye, where the air is thickest.
    float f = (float(i) + 0.5) / float(steps);
    float t = length_km * f * f;
    float dt = t - before;
    before = t;
    vec3 p = vec3(0.0, kEyeRadius, 0.0) + d * t;
    float r = length(p);
    float h = max(0.0, r - kGround);
    vec3 s_rayleigh = kRayleigh * exp(-h / kRayleighHeight);
    float dust = exp(-h / kMieHeight) * sky.quality.z;
    vec3 extinction = s_rayleigh + kMieExtinct * dust +
                      kOzone * max(0.0, 1.0 - abs(h - 25.0) / 15.0);
    float mu = dot(p / r, to_sun);
    vec3 scattered =
        SunReaching(r, mu) * (s_rayleigh * rayleigh + kMieScatter * dust * mie) +
        ScatteredTwice(r, mu) * (s_rayleigh + kMieScatter * dust);
    vec3 through = exp(-extinction * dt);
    light += left * sky.sun.w * scattered * (1.0 - through) / extinction;
    left *= through;
  }
  return light;
}
