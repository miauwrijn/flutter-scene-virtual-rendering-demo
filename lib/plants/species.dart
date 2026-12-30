import '../island/ground_cover.dart';
import '../island/island_map.dart';

/// What a plant's wood or a stone is covered with.
enum Covering {
  mangrove('bark_mangrove', 0x5C534A, (0.369, 0.353, 0.242)),
  palm('bark_palm', 0x8C7F6C, (0.233, 0.219, 0.09)),
  pine('bark_pine', 0x7C5A46, (0.183, 0.121, 0.045)),
  stone('stone', 0x8F887C, (0.229, 0.142, 0.082)),

  /// The scan of the boulder, by its own texture coordinates.
  granite('granite', 0x6A645D, (0.17, 0.1, 0.049));

  const Covering(this.texture, this.color, this.textureMean);

  /// The start of the names in assets/textures.
  final String texture;

  /// The mean color it has, in sRGB.
  final int color;

  /// The mean color of the texture, linear.
  final (double, double, double) textureMean;

  bool get isStone => this == stone || this == granite;

  /// How often the texture repeats, or 0 for texture coordinates.
  double get tilesPerMetre => switch (this) {
    granite => 0,
    stone => 0.5,
    _ => 1,
  };
}

/// A kind of plant or stone.
enum Species {
  mangroveTall('mangrove_1', Covering.mangrove),
  mangroveWide('mangrove_2', Covering.mangrove),
  mangroveYoung('mangrove_young', Covering.mangrove),
  coconutPalm('coconut_palm_1', Covering.palm),
  coconutPalmBent('coconut_palm_2', Covering.palm),
  tallPalm('tall_palm', Covering.palm),
  pine('pine_1', Covering.pine),
  pineWide('pine_2', Covering.pine),
  pineOld('old_pine', Covering.pine),
  pineYoung('young_pine', Covering.pine),
  seaLettuce('sea_lettuce', Covering.mangrove),
  seaGrape('sea_grape', Covering.mangrove),
  fern('fern', Covering.mangrove),
  driftRock('drift_rock_1', Covering.stone),
  driftRockFlat('drift_rock_2', Covering.stone);

  const Species(this.model, this.covering);

  /// The name of the file in assets/plants.
  final String model;
  final Covering covering;

  /// Whether its leaves are long and narrow, folded along the middle.
  bool get hasStraps => covering == Covering.palm;

  /// Whether it keeps still in the wind.
  bool get isStone => covering.isStone;

  /// The one drawn in its place where bakes have to be few and quick.
  Species get webStandIn => switch (this) {
    mangroveTall || mangroveYoung => mangroveWide,
    pine || pineOld || pineYoung => pineWide,
    coconutPalmBent => coconutPalm,
    seaGrape => seaLettuce,
    driftRockFlat => driftRock,
    _ => this,
  };
}

/// Plants that grow together, and where.
class Planting {
  const Planting({
    required this.on,
    required this.perHectare,
    required this.shares,
    required this.scale,
    this.steepest = 1,
    this.elevation = (0, 90),
  });

  final Growth on;

  /// How many stand on a hectare where [on] is 1.
  final double perHectare;

  /// How often each species is chosen, against the others.
  final Map<Species, double> shares;

  /// The smallest and the largest scale.
  final (double, double) scale;

  /// Metres the ground may rise in a metre.
  final double steepest;

  /// Metres above the sea, from and to.
  final (double, double) elevation;

  static const List<Planting> island = [
    // The mangroves of the mud banks.
    Planting(
      on: Growth.wood,
      perHectare: 420,
      shares: {
        Species.mangroveTall: 2,
        Species.mangroveWide: 2,
        Species.mangroveYoung: 2,
        Species.tallPalm: 0.2,
      },
      scale: (0.75, 1.2),
      steepest: 0.7,
      elevation: (0, GroundCover.pinesFrom),
    ),
    // The pines of the hills, and what grows under them.
    Planting(
      on: Growth.wood,
      perHectare: 330,
      shares: {
        Species.pine: 2,
        Species.pineWide: 2,
        Species.pineOld: 2,
        Species.pineYoung: 2,
      },
      scale: (0.75, 1.2),
      elevation: (GroundCover.pinesFrom, 90),
    ),
    Planting(
      on: Growth.wood,
      perHectare: 500,
      shares: {Species.fern: 5, Species.seaGrape: 1},
      scale: (0.4, 1),
      elevation: (GroundCover.pinesFrom, 90),
    ),
    // The palms of the cays and the scrub between them.
    Planting(
      on: Growth.palms,
      perHectare: 170,
      shares: {
        Species.coconutPalm: 2,
        Species.coconutPalmBent: 2,
        Species.tallPalm: 1.5,
        Species.mangroveWide: 1.2,
      },
      scale: (0.7, 1.2),
      steepest: 0.7,
      elevation: (0.7, 8),
    ),
    Planting(
      on: Growth.palms,
      perHectare: 950,
      shares: {Species.seaLettuce: 4, Species.seaGrape: 2, Species.fern: 3},
      scale: (0.5, 1.4),
      elevation: (0.8, 8),
    ),
    // The stones of the drift line.
    Planting(
      on: Growth.stones,
      perHectare: 160,
      shares: {Species.driftRock: 1, Species.driftRockFlat: 1},
      scale: (0.4, 1.5),
      steepest: 1.4,
    ),
  ];
}
