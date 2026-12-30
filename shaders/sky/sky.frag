// The clear sky and the sun's disc. The clouds and the haze in front of the
// scene are atmosphere.frag's.

#include <sky/air.glsl>
#ifdef SKY_FROM_TABLE
#include <sky/air_lookup.glsl>
#endif

in vec3 v_ray;

out vec4 frag_color;

// Of the shallows and the sand around, whose light reaches the shaded sides.
const vec3 kGroundColor = vec3(0.24, 0.27, 0.24);
// The sun is drawn larger than its 0.27 degrees, as on a photograph.
const float kSunRadius = 0.0075;

void main() {
  vec3 d = normalize(v_ray);
  vec3 to_sun = sky.sun.xyz;
  float ground = DistanceToGround(kEyeRadius, d.y);
  bool is_ground = ground > 0.0;
  vec3 left = vec3(1.0);
  vec3 light;
#ifdef SKY_FROM_TABLE
  if (d.y > 0.0) {
    light = ClearSky(d);
  } else
#endif
  {
    light =
        AirLight(d, is_ground ? ground : DistanceToTop(kEyeRadius, d.y), left);
  }
  if (is_ground) {
    float mu = dot(normalize(vec3(0.0, kEyeRadius, 0.0) + d * ground), to_sun);
    light += left * kGroundColor / kPi * sky.sun.w *
             (SunReaching(kGround + 0.001, mu) * max(mu, 0.0) +
              ScatteredTwice(kGround, mu) * 2.0);
  } else {
    float x = acos(clamp(dot(d, to_sun), -1.0, 1.0)) / kSunRadius;
    float limb = 1.0 - 0.6 * (1.0 - sqrt(max(0.0, 1.0 - x * x)));
    light += SunReaching(kEyeRadius, d.y) * sky.sun.w * limb * 40.0 *
             (1.0 - smoothstep(0.9, 1.0, x));
  }
  frag_color = vec4(light, 1.0);
}
