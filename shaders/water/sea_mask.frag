// The sea's surface for waterline.frag: its normal toward the eye, so that it
// points down where the surface is seen from below.

in highp vec3 v_position;
in vec3 v_normal;

uniform MaskInfo { vec4 color; }
mask_info;

out vec4 frag_color;

void main() {
  vec3 n = normalize(v_normal) * (gl_FrontFacing ? 1.0 : -1.0);
  frag_color = vec4(n * 0.5 + 0.5, mask_info.color.a);
}
