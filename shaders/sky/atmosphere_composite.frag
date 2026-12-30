// Lays atmosphere.frag's smaller picture over the scene. A pixel takes the four
// texels round it by how near their depths are to its own, so that the haze of
// a far hill does not smear over a near branch.

uniform sampler2D input_color;
uniform highp sampler2D scene_depth;
uniform sampler2D atmosphere;

in vec2 v_uv;

out vec4 frag_color;

void main() {
  vec4 scene = texture(input_color, v_uv);
  float depth = textureLod(scene_depth, v_uv, 0.0).r;
  vec2 size = vec2(textureSize(atmosphere, 0));
  vec2 at = v_uv * size - 0.5;
  vec2 corner = floor(at), f = at - corner;
  vec4 sum = vec4(0.0);
  float total = 0.0;
  for (int i = 0; i < 4; i++) {
    vec2 o = vec2(float(i & 1), float(i >> 1));
    vec2 uv = clamp((corner + o + 0.5) / size, vec2(0.0), vec2(1.0));
    float gap = (textureLod(scene_depth, uv, 0.0).r - depth) / max(depth, 0.05);
    vec2 share = mix(1.0 - f, f, o);
    float weight = share.x * share.y / (1.0 + gap * gap * 400.0) + 1.0e-6;
    sum += textureLod(atmosphere, uv, 0.0) * weight;
    total += weight;
  }
  vec4 air = sum / total;
  frag_color = vec4(scene.rgb * (1.0 - air.a) + air.rgb * scene.a, scene.a);
}
