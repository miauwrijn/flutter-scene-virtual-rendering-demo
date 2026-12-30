// Fills the table of air_table.glsl.

#include <sky/air.glsl>
#include <sky/air_table.glsl>

in vec2 v_uv;

out vec4 frag_color;

// The table's size in lib/sky/sky_tables.dart. The edge texels hold the edges.
const vec2 kAirTable = vec2(256.0, 128.0);

void main() {
  vec3 d = AirTableDirection((v_uv * kAirTable - 0.5) / (kAirTable - 1.0));
  vec3 left = vec3(1.0);
  frag_color = vec4(AirLight(d, DistanceToTop(kEyeRadius, d.y), left), 1.0);
}
