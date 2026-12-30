// Sunlight that enters flesh, spreads and leaves elsewhere. An approximation
// for round shapes: each color wraps around the shape as far as it travels, and
// what is left after the way through comes out on the far side.

// The sun's shadow outside of a shape that is `thickness` metres thick, so that
// it does not shade itself.
float SunOutside(float thickness) {
#if !defined(FLUTTER_SCENE_SKIP_SHADOWS) && \
    !defined(FLUTTER_SCENE_NO_DIRECTIONAL_LIGHT) && \
    !defined(FLUTTER_SCENE_NO_ENGINE_RADIANCE)
  if (frag_info.casts_shadow > 0.5) {
    vec3 to_sun = -normalize(frag_info.directional_light_direction.xyz);
    return SampleShadow(v_position + to_sun * thickness, to_sun);
  }
#endif
  return 1.0;
}

// The light to add to that of the surface. `scatter` is how far each color
// travels in metres, `radius` that of the shape.
vec3 SubsurfaceSunlight(vec3 n, vec3 color, vec3 scatter, float radius) {
  if (frag_info.has_directional_light < 0.5) return vec3(0.0);
  const float pi = 3.14159265;
  vec3 travel = normalize(frag_info.directional_light_direction.xyz);
  float facing = -dot(n, travel);

  // Around the edge of the shade.
  vec3 wrap = clamp(scatter / radius, 0.0, 1.0);
  vec3 wrapped = clamp((facing + wrap) / ((1.0 + wrap) * (1.0 + wrap)), 0.0,
                       1.0);
  vec3 around = max(wrapped - max(facing, 0.0), 0.0);

  // Straight through, strongest against the sun and where the shape is thin.
  float toward = max(dot(GetViewDirection(), normalize(travel - 0.35 * n)),
                     0.0);
  float edge = 1.0 - abs(dot(n, GetViewDirection()));
  vec3 way = vec3(2.0 * radius * mix(1.0, 0.25, edge * edge)) / scatter;
  vec3 through = exp(-way) * (0.25 + 1.5 * pow(toward, 3.0));

  vec3 light = around + through;
  if (light.r < 0.002) return vec3(0.0);
  return frag_info.directional_light_color.rgb * color / pi * light *
         SunOutside(2.4 * radius);
}
