// The sun through a leaf: a thin slab lit from behind. The engine's own
// transmission takes the sun's light after its shadow and facing, which leave
// nothing on the side of a leaf the eye sees against the sun.

// The sun's shadow at the leaf, which is thin enough for one lookup to serve
// both of its sides.
float SunBehindLeaf(vec3 n_geometry) {
#if !defined(FLUTTER_SCENE_SKIP_SHADOWS) && \
    !defined(FLUTTER_SCENE_NO_DIRECTIONAL_LIGHT) && \
    !defined(FLUTTER_SCENE_NO_ENGINE_RADIANCE)
  if (frag_info.casts_shadow > 0.5) {
    return SampleFragmentShadow(v_position, n_geometry);
  }
#endif
  return 1.0;
}

vec3 SunThroughLeaf(vec3 n, vec3 n_geometry, vec3 color, float transmission,
                    float forward_scatter) {
  if (frag_info.has_directional_light < 0.5) return vec3(0.0);
  vec3 travel = normalize(frag_info.directional_light_direction.xyz);
  const float wrap = 0.2;
  float back = clamp((dot(n, travel) + wrap) / (1.0 + wrap), 0.0, 1.0);
  back *= 1.0 - clamp(-dot(n_geometry, travel) / 0.15, 0.0, 1.0);
  if (back <= 0.0) return vec3(0.0);
  const float power = 4.0, pi = 3.14159265;
  float toward = max(dot(GetViewDirection(), travel), 0.0);
  float lobe = (1.0 - forward_scatter) / pi +
               forward_scatter * (power + 1.0) / (2.0 * pi) *
                   pow(toward, power);
  return frag_info.directional_light_color.rgb * color *
         (transmission * back * lobe * SunBehindLeaf(n_geometry));
}
