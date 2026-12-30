// The clouds' cover and reach round the eye, seen from above.

#include <sky/air.glsl>
#include <sky/cloud_shape.glsl>

in vec2 v_uv;

out vec4 frag_color;

void main() {
  frag_color = vec4(CloudShape(cloud_map_info.place.xy +
                               (v_uv - 0.5) * cloud_map_info.place.z),
                    0.0, 1.0);
}
