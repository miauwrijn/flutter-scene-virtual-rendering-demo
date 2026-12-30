# Virtual Rendering

A group of tropical islands drawn with
[flutter_scene](https://github.com/bdero/flutter_scene), to show what its
virtualized renderer does in one scene. It uses a branch of a fork, see
`pubspec.yaml`.

- **Virtual geometry** for the ground, the plants, the stones, the wreck and the
  tentacles: billions of triangles in the scene, of which a few million are
  drawn. Up close the heights of the sand's scan displace the ground's triangles.
- **Skinned virtual geometry** for the tentacles, which bend with 20 joints and
  swell with morph targets. Their material scatters light under the skin.
- **Virtual shadow maps** for the sun.
- **A runtime virtual texture** for the ground. The stones and trunks read it to
  blend into the sand and the grass around them.
- **Surface cache global illumination**, best seen on the wreck.
- **Temporal anti-aliasing** at full resolution, ambient occlusion, bloom and
  auto exposure.
- A physical sky with volumetric clouds, and a sea with waves on the shore,
  caustics and refraction, made in this project with custom materials and a
  custom render pass.

## Running it

It needs a recent beta of Flutter.

**macOS.** Flutter GPU is turned on in `macos/Runner/Info.plist`.

```sh
flutter run --profile -d macos
```

The first start bakes the plants, which takes a minute or two. The result is
kept in the app's cache folder and baked again when a model changes.

**Web**, in a browser with WebGPU:

```sh
flutter run --profile -d chrome --dart-define=flutter_scene.webgpu=true
```

The hook settings in `pubspec.yaml` (`flutter_scene_webgpu: true`) compile the
shaders for it. A browser keeps no bakes and does them on the page's own thread,
so every start is slow there, and it draws fewer kinds of plants.

## Controls

| | |
|---|---|
| Drag | Look around |
| W A S D | Fly |
| Q, E | Down, up |
| Shift | Faster |

The panel has the viewpoints, a switch for each technique, the time of day and
the debug views of the engine.

## Structure

| | |
|---|---|
| `lib/app` | The screen, the panel, the viewpoints and the scene's set-up |
| `lib/island` | The heights of the islands and what covers them |
| `lib/terrain` | The ground's mesh, its virtual texture and the sand's relief |
| `lib/plants` | The species, where they stand and their materials |
| `lib/water`, `lib/sky` | The sea, and the sky with its clouds |
| `lib/tentacles`, `lib/wreck` | What lies off the beach |
| `lib/rendering` | The cache of baked geometry |
| `assets/materials`, `shaders` | The materials and what they share |

## Assets

All textures and models from elsewhere are
[CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/), resized and
repacked.

| Asset | Source |
|---|---|
| Ground: meadow | Poly Haven, [Aerial Grass Rock](https://polyhaven.com/a/aerial_grass_rock) |
| Ground: rock, and the drift rocks | Poly Haven, [Rock Face 03](https://polyhaven.com/a/rock_face_03) |
| Ground: shells | Poly Haven, [Rocks Ground 02](https://polyhaven.com/a/rocks_ground_02) |
| Ground: sand | ambientCG, [Ground093C](https://ambientcg.com/view?id=Ground093C) |
| Mangrove bark | ambientCG, [Bark007](https://ambientcg.com/view?id=Bark007) |
| Palm bark | ambientCG, [Bark013](https://ambientcg.com/view?id=Bark013) |
| Pine bark | Poly Haven, [Bark Brown 01](https://polyhaven.com/a/bark_brown_01) |
| Granite boulder | Poly Haven, [Namaqualand Boulder 03](https://polyhaven.com/a/namaqualand_boulder_03) |
| Shipwreck | Poly Haven, [Ship Pinnace](https://polyhaven.com/a/ship_pinnace), with holes torn in the hull and the sails |

The plants, the tentacles, the clouds and the islands are generated. The hex
tiling of the ground follows Morten Mikkelsen, *Practical Real-Time Hex-Tiling*,
JCGT 2022.
