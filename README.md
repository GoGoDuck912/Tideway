# Tideway

![Tideway on Sydney Harbour at golden hour](docs/images/harbour.jpg)

Race from Circular Quay to Manly, take a windsurf board through Iron Cove or follow the Parramatta River west to Olympic Park. **Tideway** is a single-player water sports game built with Godot 4.5.1. The harbour, passing ferries, wind and wakes run locally.

Created by [Peike Li](https://github.com/GoGoDuck912) with AI assistance in programming, artwork and testing.

**[Download for Apple Silicon](https://github.com/GoGoDuck912/Tideway/releases/download/v0.15.0/Tideway-0.15.0-macOS-arm64.zip)** · [All release files](https://github.com/GoGoDuck912/Tideway/releases/tag/v0.15.0) · [Controls](docs/CONTROLS.md) · [Building from source](docs/BUILD.md) · [Credits and licences](THIRD_PARTY_NOTICES.md)

## Play on a Mac

Download [`Tideway-0.15.0-macOS-arm64.zip`](https://github.com/GoGoDuck912/Tideway/releases/download/v0.15.0/Tideway-0.15.0-macOS-arm64.zip), extract it and open **Tideway.app**. The app includes the entire harbour. It runs offline on Apple Silicon and uses Metal. Allow 5 GB for the download, the extracted game and the shader cache.

The app is signed locally and has no Apple notarisation. If macOS blocks it, use the source instructions below. The first launch can take several minutes while Metal compiles shaders. Start with **Balanced** and use `]` to change the graphics preset.

**First ride** · Press `3` for Explore, pick a launch point with `←` or `→` and press `Return`. Use `W` to accelerate, `A` and `D` to turn, and `G` to jump at speed. Press `B` to switch to windsurfing. On a board, use `Z` to tack or `X` to gybe.

**Controller** · Connect a Switch Pro Controller, paired Joy-Con or a standard gamepad. At the title screen, press `G` to test the layout. English is the default. Press `/` to switch to simplified Chinese.

| Race the harbour | Windsurf the headlands |
| --- | --- |
| ![A jet ski race leaving Circular Quay](docs/images/race.jpg) | ![A windsurfer carving through the wake](docs/images/windsurf.jpg) |

## Choose your ride

| Mode | What to try |
| --- | --- |
| Race | Line up against three rivals on 15 courses. Try **Bridge Blitz** for a short sprint. |
| Time trial | Record a clean finish, then chase your best run as a ghost. |
| Explore | Launch from 60 locations, collect landmark stamps and use the chart to travel between bays. |
| Freestyle | Chain tricks and landings in ten areas with either craft. |
| Cruise | Follow a course at one of three speeds. Steer to take over. |
| Cup series | Race three heats in each of six cups with separate standings for each difficulty. |

Press `Shift+P` to watch the one-minute harbour film. For a longer trip, choose **Ferry tour** on the title screen. Skip between 19 chapters, walk the deck in the final chapter or press `Return` to ride nearby. Both journeys use the same world as the game.

![A jet ski airborne beside the Sydney Opera House](docs/images/jump.jpg)

## Run from source

Install [Godot 4.5.1 Standard](https://godotengine.org/download/archive/4.5.1-stable/) and Python 3.9 or later. From a clone of the repository hosting the release, run the following commands.

```sh
python3 tools/harbour.py fetch
godot --path game
```

If you downloaded the source ZIP or cloned a fork, download [`Tideway-Harbour-0.15.0.zip`](https://github.com/GoGoDuck912/Tideway/releases/download/v0.15.0/Tideway-Harbour-0.15.0.zip). Run the installer with your local archive path.

```sh
python3 tools/harbour.py install /path/to/Tideway-Harbour-0.15.0.zip
```

Open [game/project.godot](game/project.godot) in the editor and press `F5`, or run `godot --path game`. The installer checks the archive and individual files against [the manifest](game/assets.json). See [Build and verification](docs/BUILD.md) for the macOS command, tests and packaging instructions.

## Licence

Original game code, shaders and tools are licensed under [MIT](LICENSE). Keep the copyright and licence notice when distributing copies or substantial portions. Artwork, geographic databases, models, recordings and trademarks have separate terms. Read the [credits and licences](THIRD_PARTY_NOTICES.md) before reusing them.

Map data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) under [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). Sydney Opera House mesh adapted from [Nick Reinhardt's model](https://sketchfab.com/3d-models/sydney-opera-house-317b2d540f0a4f7e8d87dd3b0372712d) under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Full credits are available in the game with `F1`.

Tideway is a game. Its routes, water depths, buildings and boat movements are approximate. Never use it for navigation.
