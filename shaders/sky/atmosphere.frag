// The clouds and the air between the eye and the scene, at a part of the
// resolution. Writes their light and how much they hide.
// atmosphere_composite.frag lays it over the picture.

#include <sky/air.glsl>
#include <sky/air_lookup.glsl>
#include <sky/cloud_turn.glsl>
#include <view_projection.glsl>

uniform highp sampler2D scene_depth;
// clouds.frag's picture, and what this shader kept of the clouds a frame ago.
uniform sampler2D clouds;
uniform sampler2D clouds_before;

uniform PostCameraInfo {
  vec4 projection;
  vec4 camera_right;
  vec4 camera_up;
  vec4 camera_forward;
  vec4 camera_position;
}
camera;

// The camera a frame ago, less the wind's drift since. 1 in the last number if
// there was one.
uniform CameraBefore {
  vec4 projection;
  vec4 right;
  vec4 up;
  vec4 forward;
  vec4 position;
}
before;

in vec2 v_uv;

layout(location = 0) out vec4 frag_color;
layout(location = 1) out vec4 clouds_kept;

// The clouds at this texel, which stand about at [place].
vec4 CloudsKept(vec3 place) {
  vec2 texel = floor(gl_FragCoord.xy);
  vec3 way = place - before.position.xyz;
  vec3 view = vec3(dot(way, before.right.xyz), dot(way, before.up.xyz),
                   dot(way, before.forward.xyz));
  vec2 uv = UvFromViewPosition(
      view, before.projection.xy,
      vec3(before.right.w, before.up.w, before.forward.w));
  bool is_known = before.position.w > 0.5 && view.z > 0.0 &&
                  all(greaterThanEqual(uv, vec2(0.0))) &&
                  all(lessThanEqual(uv, vec2(1.0)));
  vec2 size = vec2(textureSize(clouds, 0));
  if (!is_known) {
    return textureLod(clouds,
                      ((texel - cloud_turn.turn.xy) * 0.5 + 0.5) / size, 0.0);
  }
  vec4 old = textureLod(clouds_before, uv, 0.0);
  if (any(notEqual(mod(texel, 2.0), cloud_turn.turn.xy))) return old;
  return mix(old, texelFetch(clouds, ivec2(texel * 0.5), 0), 0.5);
}

// The air up to [far] metres in closed form, as its density hardly changes over
// the few kilometres here.
vec4 AirBetween(vec3 eye, vec3 d, float far) {
  float height = max(eye.y + d.y * far * 0.5, 0.0);
  vec3 rayleigh = vec3(5.8e-6, 13.5e-6, 33.1e-6) * exp(-height / 8000.0);
  float mie = 2.1e-5 * sky.quality.z * exp(-height / 1200.0);
  vec3 extinction = rayleigh + mie * 1.11;
  vec3 through = exp(-extinction * far);
  float r = kGround + max(eye.y, 0.0) * 0.001;
  float nu = dot(d, sky.sun.xyz);
  vec3 sunlight = sky.sun.w * SunReaching(r, sky.sun.y) * 4.0 * kPi * 0.4;
  vec3 skylight = sky.sun.w * ScatteredTwice(r, sky.sun.y) * 3.5 * 0.6;
  vec3 tint = rayleigh / dot(rayleigh, vec3(0.3333));
  vec3 source = sunlight * (rayleigh * RayleighPhase(nu) +
                            mie * HenyeyGreenstein(nu, 0.76)) +
                skylight * (rayleigh * tint + mie);
  return vec4(source / extinction * (1.0 - through),
              1.0 - dot(through, vec3(0.2126, 0.7152, 0.0722)));
}

void main() {
  float depth = textureLod(scene_depth, v_uv, 0.0).r;
  bool is_sky = depth >= camera.projection.w * 0.999;
  vec3 view = ViewPositionFromUv(
      v_uv, 1.0, camera.projection.xy,
      vec3(camera.camera_right.w, camera.camera_up.w, camera.camera_forward.w));
  vec3 ray = camera.camera_right.xyz * view.x + camera.camera_up.xyz * view.y +
             camera.camera_forward.xyz * view.z;
  float unit = length(ray);
  vec3 d = ray / unit;
  vec3 eye = camera.camera_position.xyz;
  float far = is_sky ? 1.0e9 : depth * unit;

  // The far sea fades into the sky at the horizon, or it would end in a line.
  float lost = 0.0;
  if (d.y < 0.0) {
    float to_sea = max(eye.y, 0.5) / -d.y;
    far = min(far, to_sea);
    float q = min(far, 1.0e5) / 7000.0;
    lost = 1.0 - exp(-q * q);
  } else if (is_sky) {
    lost = 1.0 - smoothstep(0.0, 0.006, d.y);
  }

  vec4 air = vec4(0.0);
  if (far < 1.0e8) air = AirBetween(eye, d, min(far, 30000.0));
  if (lost > 0.004) {
    vec3 level = normalize(vec3(d.x, max(d.y, 0.002), d.z));
    air = mix(air, vec4(ClearSky(level), 1.0), lost);
  }

  // Where the clouds begin along the ray.
  float steepness = abs(d.y) < 0.002 ? 0.002 : d.y;
  float a = (sky.cloud.z - eye.y) / steepness;
  float from = max(min(a, a + sky.cloud.w / steepness), 0.0);
  vec4 kept = CloudsKept(eye + d * min(from, 90000.0));
  clouds_kept = kept;
  vec4 cloud = is_sky || far > from ? kept : vec4(0.0);
  frag_color = vec4(cloud.rgb + (1.0 - cloud.a) * air.rgb,
                    cloud.a + (1.0 - cloud.a) * air.a);
}
