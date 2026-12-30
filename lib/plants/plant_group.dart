import 'species.dart';

/// Plants and stones that are shown or hidden together.
enum PlantGroup {
  pines,
  palms,
  shrubs,
  grass,
  stones;

  static PlantGroup of(Covering covering) => switch (covering) {
    Covering.pine => pines,
    Covering.palm => palms,
    Covering.mangrove => shrubs,
    Covering.stone || Covering.granite => stones,
  };
}
