// What an eye in the water sees. Each pixel is on one side of the surface, so
// that a picture taken half in the water shows both, with a film of water
// along the line between them.

#include <view_projection.glsl>
#include <water/caustics.glsl>

uniform sampler2D input_color;
uniform highp sampler2D scene_depth;
// sea_mask.frag, with coverage in alpha.
uniform sampler2D sea_mask;

uniform PostCameraInfo {
  vec4 projection;
  vec4 camera_right;
  vec4 camera_up;
  vec4 camera_forward;
  vec4 camera_position;
}
camera;

uniform WaterInfo {
  // The sea's clock, the daylight from 0 to 1 and how far from the sea's level
  // the eye can meet a wave (m).
  vec4 clock;
  // The size of a pixel and the thickness of the film in pixels.
  vec4 film;
}
water;

in vec2 v_uv;

out vec4 frag_color;

const int kSteps = 12;
const int kHalvings = 4;
const int kTaps = 12;

// Its length is the distance to the eye at a depth of 1.
vec3 RayAt(vec2 uv) {
  vec3 view = ViewPositionFromUv(
      uv, 1.0, camera.projection.xy,
      vec3(camera.camera_right.w, camera.camera_up.w, camera.camera_forward.w));
  return camera.camera_right.xyz * view.x + camera.camera_up.xyz * view.y +
         camera.camera_forward.xyz * view.z;
}

bool IsUnder(vec2 uv) {
  vec4 surface = textureLod(sea_mask, uv, 0.0);
  if (surface.a > 0.5) return surface.y < 0.5;
  // Without a surface ahead, the ray stays in the water if it goes down and in
  // the air if it goes up.
  return RayAt(uv).y < 0.0;
}

vec3 Blurred(vec2 uv, float radius) {
  vec3 sum = textureLod(input_color, uv, 0.0).rgb;
  if (radius < 0.5) return sum;
  for (int i = 0; i < kTaps; i++) {
    float angle = float(i) * 2.39996 + 0.39;
    float r = sqrt((float(i) + 0.5) / float(kTaps)) * radius;
    vec2 at = uv + vec2(cos(angle), sin(angle)) * r * water.film.xy;
    sum += textureLod(input_color, clamp(at, 0.001, 0.999), 0.0).rgb;
  }
  return sum / float(kTaps + 1);
}

// [scene] through the water in front of it.
vec3 ThroughWater(vec3 scene) {
  float depth = textureLod(scene_depth, v_uv, 0.0).r;
  vec3 ray = RayAt(v_uv);
  float unit = length(ray), far = depth * unit;
  vec3 d = ray / unit, eye = camera.camera_position.xyz;
  vec3 bed = eye + d * far;
  float shown = exp(bed.y * 0.3) * smoothstep(0.0, 0.3, -bed.y) *
                (1.0 - smoothstep(10.0, 25.0, far)) * water.clock.y;
  if (shown > 0.01) {
    scene *= 1.0 + 1.4 * shown *
                       Caustics(bed.xz / 0.54, water.clock.x * 0.77, 1.0);
  }
  // As the sea's own colors, from a clear lagoon to the deep.
  vec3 color = mix(vec3(0.0823, 0.439, 0.486), vec3(0.012, 0.16, 0.28),
                   smoothstep(1.0, 20.0, -eye.y - d.y * min(far, 12.0))) *
               (0.03 + 0.97 * pow(water.clock.y, 1.5));
  // Sand right in front of the lens would look dry without some water.
  vec3 through = exp(-max(far, 3.0) * vec3(0.1, 0.042, 0.034));
  return scene * through + color * (1.0 - through);
}

void main() {
  vec4 scene = textureLod(input_color, v_uv, 0.0);
  bool under = IsUnder(v_uv);
  float film = water.film.z;
  // Toward the sky in the picture.
  vec2 up = vec2(camera.camera_right.y, camera.camera_up.y);
  up = dot(up, up) > 1.0e-6 ? normalize(up) : vec2(0.0, 1.0);
  vec2 to_air = vec2(up.x, -up.y) * water.film.xy;

  // How many films this is over the line, less than 0 in the water.
  float u = under ? -1.0e3 : 1.0e3;
  if (abs(camera.camera_position.y) < water.clock.z) {
    float range = (under ? 4.0 : 1.6) * film;
    vec2 toward = under ? to_air : -to_air;
    float near = 0.0, far = -1.0;
    for (int i = 1; i <= kSteps; i++) {
      float d = range * float(i) / float(kSteps);
      if (IsUnder(clamp(v_uv + toward * d, 0.0005, 0.9995)) != under) {
        far = d;
        break;
      }
      near = d;
    }
    if (far > 0.0) {
      for (int i = 0; i < kHalvings; i++) {
        float d = 0.5 * (near + far);
        if (IsUnder(clamp(v_uv + toward * d, 0.0005, 0.9995)) != under) {
          far = d;
        } else {
          near = d;
        }
      }
      u = 0.5 * (near + far) / film * (under ? -1.0 : 1.0);
    }
  }
  if (!under && u > 1.6) {
    frag_color = scene;
    return;
  }

  // The film over the line, and the bright water under it, bend the picture
  // toward the line and blur it.
  float bent = under ? exp(u / 1.2) : 1.0 - smoothstep(0.0, 1.0, u);
  vec2 uv = v_uv + to_air * bent * film * (under ? -0.9 : 0.9);
  vec3 color = Blurred(clamp(uv, 0.001, 0.999), 0.5 * film * bent);
  if (under) {
    color = ThroughWater(color);
    // The surface right under the line mirrors what is over it.
    vec2 over = v_uv + to_air * (0.5 - 2.0 * u) * film;
    vec3 mirrored = textureLod(input_color, clamp(over, 0.001, 0.999), 0.0).rgb;
    vec3 silver = mix(color, mirrored, 0.6) * 1.25 +
                  vec3(0.06, 0.08, 0.085) * water.clock.y;
    color = mix(color, silver, 0.6 * exp(u / 0.45));
    // Half of the other side at the line, or it would be a step.
    vec2 across = v_uv + to_air * (1.5 - u * film);
    color = mix(color,
                textureLod(input_color, clamp(across, 0.001, 0.999), 0.0).rgb,
                0.5 * exp(-4.0 * u * u));
  } else {
    color *= mix(vec3(1.0), vec3(0.51, 0.69, 0.71), bent);
  }
  // Dark on the line and bright where the film ends.
  float line = u / 0.6, lip = (u - 1.05) / 0.14;
  color *= 1.0 - 0.7 * exp(-line * line);
  color += (color * 0.8 + vec3(0.05) * water.clock.y) * exp(-lip * lip);
  frag_color = vec4(color, scene.a);
}
