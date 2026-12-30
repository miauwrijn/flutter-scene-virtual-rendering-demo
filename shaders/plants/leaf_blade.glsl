// What a leaf looks like up close: its veins, its fold and its two sides.

// The kinds of leaves, as LeafBlade in lib/plants/plant_materials.dart.
const int kPlainBlade = 0;
const int kBroadBlade = 1;
const int kStrapBlade = 2;

struct LeafBlade {
  vec3 normal;
  vec3 color;
  // The color of the light that comes through.
  vec3 through;
  float roughness;
  float specular;
};

float BladeNoise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  vec4 h = fract(sin(vec4(dot(i, vec2(12.99, 78.23)),
                          dot(i + vec2(1.0, 0.0), vec2(12.99, 78.23)),
                          dot(i + vec2(0.0, 1.0), vec2(12.99, 78.23)),
                          dot(i + 1.0, vec2(12.99, 78.23)))) * 4375.85);
  return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

LeafBlade BladeAt(GeometrySurface surface, int kind, vec3 color,
                  float roughness) {
  LeafBlade blade;
  blade.normal = surface.normal;
  blade.color = color;
  blade.through = color;
  blade.roughness = roughness;
  blade.specular = 1.0;
  if (kind == kPlainBlade) return blade;
  // The leaves around it hide most of the sky that it would mirror, which no
  // occlusion on the screen is fine enough to tell. The voxels of a far crown
  // too, or it turned grey where they begin.
  blade.specular = 0.4;

  // Along the leaf from 0 to 1, and across it from -1 to 1. A strap's lie in the
  // middle of the mask (StrapLeaves in lib/plants/strap_leaves.dart).
  vec2 uv = surface.uv, dx = surface.uv_dx, dy = surface.uv_dy;
  if (kind == kStrapBlade) {
    uv = (uv - vec2(0.4, 0.45)) * 10.0;
    dx *= 10.0;
    dy *= 10.0;
  }
  float along = uv.x, across = uv.y * 2.0 - 1.0;
  float side = across < 0.0 ? -1.0 : 1.0, out_ = abs(across);

  // Directions along and across the leaf on its surface. Stems have none.
  highp vec3 n = surface.normal;
  highp vec3 rx = cross(surface.position_dy, n);
  highp vec3 ry = cross(n, surface.position_dx);
  float turn = dot(surface.position_dx, rx) < 0.0 ? -1.0 : 1.0;
  highp vec3 to_tip = (rx * dx.x + ry * dy.x) * turn;
  highp vec3 to_edge = (rx * dx.y + ry * dy.y) * turn;
  highp float tip2 = dot(to_tip, to_tip), edge2 = dot(to_edge, to_edge);
  if (tip2 < 1e-24 || edge2 < 1e-24) return blade;
  to_tip *= inversesqrt(tip2);
  to_edge *= inversesqrt(edge2);

  float width = length(vec2(dx.y, dy.y)) * 2.0;
  float up = surface.front_facing ? 1.0 : -1.0;
  float vein_count = kind == kBroadBlade ? 9.0 : 4.0;
  // Side veins leave the middle one at a slant. A strap's run along it.
  float vein = kind == kBroadBlade ? along * vein_count - out_ * 2.2
                                   : out_ * vein_count;
  float vein_width = kind == kBroadBlade
      ? length(vec2(dx.x, dy.x)) * vein_count + width * 2.2
      : width * vein_count;
  float veins = 1.0 - smoothstep(0.2, 0.5, vein_width);
  float fold = 1.0 - smoothstep(0.25, 0.9, width);

  // The blade swells between its veins and bends down to its edges.
  float wave = sin(6.2831853 * vein);
  float ridge = 0.5 + 0.5 * cos(6.2831853 * vein);
  vec3 tilt = to_edge * side *
              (kind == kBroadBlade ? 0.36 * out_ - 0.1 : 0.4) * fold;
  if (veins > 0.0) {
    vec3 over = kind == kBroadBlade
        ? normalize(to_tip * 0.8 - to_edge * side * 0.6)
        : to_edge * side;
    tilt -= over * wave * ridge * (kind == kBroadBlade ? 0.14 : 0.1) * veins;
  }
  blade.normal = normalize(n + tilt * up);

  float line = ridge * ridge;
  line *= line;
  line *= line * veins;
  float middle = (1.0 - smoothstep(0.035, 0.035 + max(width, 0.06), out_)) * fold;
  float blotch = BladeNoise(uv * vec2(7.0, 5.0)) * 0.6 + BladeNoise(uv * vec2(23.0, 17.0)) * 0.4;
  color *= 1.0 + (blotch - 0.5) * 0.3 * fold;
  color *= mix(1.0, 0.86 + 0.24 * out_, fold);
  vec3 pale = color * vec3(1.55, 1.4, 1.25);
  color = mix(color, pale, max(line * 0.55, middle));
  if (kind == kStrapBlade) {
    // Straps dry from the tip.
    color = mix(color, dot(color, vec3(0.3, 0.6, 0.1)) * vec3(1.45, 1.0, 0.45),
                smoothstep(0.72, 1.0, along + (blotch - 0.5) * 0.3) * 0.6);
  }
  blade.through = color * vec3(1.12, 1.1, 0.55) *
                  (1.0 - 0.45 * max(line, middle));
  if (surface.front_facing) {
    // Wax, which mirrors less where the veins are.
    blade.roughness = mix(roughness * 0.78, roughness, max(line, blotch * 0.6));
  } else {
    // The underside has no wax and is paler.
    color = mix(color, vec3(dot(color, vec3(0.3, 0.6, 0.1))), 0.25) * 1.12;
    blade.roughness = 0.8;
    blade.specular = 0.25;
  }
  blade.color = color;
  return blade;
}
