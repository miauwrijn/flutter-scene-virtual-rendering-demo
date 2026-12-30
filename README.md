# Virtual Rendering

![The beach, with the shipwreck behind it](docs/screenshots/beach.jpg)

> [!WARNING]
> **This needs Flutter's `main` channel. It does not work on stable.**
>
> On stable (3.50.4) it builds and starts, but without virtual geometry: the
> trees are bare and there is no grass. It was last tested with
> `3.52.0-1.0.pre-450`.
>
> ```sh
> flutter channel main
> flutter upgrade
> ```
>
> It also uses a branch of a fork of flutter_scene and Flutter GPU, which are
> both still changing, so a newer `main` can break it.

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
  caustics and refraction that the camera can dive into. Both are made in this
  project with custom materials and custom render passes.

## Screenshots

| Half in the water | The islands |
|---|---|
| ![The wreck from half under water](docs/screenshots/waterline.jpg) | ![The islands from the air](docs/screenshots/islands.jpg) |

| Mangroves | Pines |
|---|---|
| ![A mangrove forest from above](docs/screenshots/mangroves.jpg) | ![Pines on a slope](docs/screenshots/pines.jpg) |

### How it is drawn

The panel's debug views color the picture by what it is made of.

| Shaded | Triangles | Clusters |
|---|---|---|
| ![The wreck](docs/screenshots/wreck.jpg) | ![A color for each triangle of the wreck](docs/screenshots/wreck_triangles.jpg) | ![A color for each cluster of the wreck](docs/screenshots/wreck_clusters.jpg) |
| ![Palms and shrubs](docs/screenshots/palms.jpg) | ![A color for each triangle of the palms](docs/screenshots/palms_triangles.jpg) | ![A color for each cluster of the palms](docs/screenshots/palms_clusters.jpg) |

| Detail levels | Shadow pages | Bounced light |
|---|---|---|
| ![A color for each level of detail](docs/screenshots/palms_detail.jpg) | ![A color for each page of the virtual shadow map](docs/screenshots/palms_shadow_pages.jpg) | ![Only the bounced light](docs/screenshots/palms_bounced_light.jpg) |

## Running it

It needs Flutter's `main` channel, see the warning at the top. After switching
channels or pulling changes to the shaders, stop the app and run it again: a hot
restart keeps the old shaders.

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

Nothing stops the camera, so it can dive into the sea and fly into the ground.

The panel has the viewpoints, a switch for each technique, the time of day and
the debug views of the engine.

With virtual geometry off, the nearest plants are drawn with all their triangles
as ordinary meshes, up to 60 million, and the others with fewer and larger
leaves. All of them in full would be over ten billion. Expect it to be slow.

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
