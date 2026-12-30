// The random numbers that clouds.glsl builds its patterns from: for each point
// of a grid its own and those of the three points after it. The march reads
// them here, as working them out at each step took most of its time.

#include <sky/lattice.glsl>

out vec4 frag_color;

void main() {
  vec2 i = floor(gl_FragCoord.xy) - kLatticeOrigin;
  frag_color = vec4(LatticeHash(i), LatticeHash(i + vec2(1.0, 0.0)),
                    LatticeHash(i + vec2(0.0, 1.0)),
                    LatticeHash(i + vec2(1.0, 1.0)));
}
