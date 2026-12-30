// The grid of random numbers behind the clouds (cloud_lattice.frag).

// Which texel holds the point (0, 0).
const vec2 kLatticeOrigin = vec2(256.0);

float LatticeHash(vec2 p) {
  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
