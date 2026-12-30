// The clouds are worked out for one in four texels a frame, in a picture of half
// the width and height, and atmosphere.frag keeps the others from before.

uniform CloudTurn {
  // Which texel of each two by two has its turn, and the size of the whole
  // picture.
  vec4 turn;
}
cloud_turn;
