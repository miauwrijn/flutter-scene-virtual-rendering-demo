// The clouds along the eye's rays, whatever the scene hides of them, so that
// they are known where a leaf moves away.

#include <sky/air.glsl>
#include <sky/clouds.glsl>
#include <sky/cloud_turn.glsl>
#include <view_projection.glsl>

uniform PostCameraInfo {
  vec4 projection;
  vec4 camera_right;
  vec4 camera_up;
  vec4 camera_forward;
  vec4 camera_position;
}
camera;

out vec4 frag_color;

void main() {
  frag_color = vec4(0.0);
  if (sky.quality.w < 0.5) return;
  vec2 texel = floor(gl_FragCoord.xy) * 2.0 + cloud_turn.turn.xy + 0.5;
  vec3 view = ViewPositionFromUv(
      min(texel / cloud_turn.turn.zw, vec2(1.0)), 1.0, camera.projection.xy,
      vec3(camera.camera_right.w, camera.camera_up.w, camera.camera_forward.w));
  vec3 d = normalize(camera.camera_right.xyz * view.x +
                     camera.camera_up.xyz * view.y +
                     camera.camera_forward.xyz * view.z);
  // Another start every frame, which the frames after it average.
  float jitter = fract(sin(dot(texel + fract(sky.cloud_motion.w * 7.13) * 91.0,
                               vec2(12.9898, 78.233))) * 43758.5453);
  frag_color = Clouds(camera.camera_position.xyz, d, 1.0e9, jitter);
}
