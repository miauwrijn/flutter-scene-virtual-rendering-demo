// Reads air_table.frag's table.

#include <sky/air_table.glsl>

uniform highp sampler2D air_table;

// The light of the clear sky along [d], over the horizon.
vec3 ClearSky(vec3 d) {
  vec2 size = vec2(textureSize(air_table, 0));
  return textureLod(air_table,
                    (AirTableAt(d) * (size - 1.0) + 0.5) / size, 0.0).rgb;
}
