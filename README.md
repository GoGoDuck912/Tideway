# Tideway

**Sydney Harbour at 1:1 map scale.** A free, open-world jet ski and windsurfing game that runs in real time on a 16 GB MacBook Pro.

<a href="https://youtu.be/uHut1D5Qumg">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/images/making-tideway.jpg">
    <source type="image/webp" srcset="docs/images/making-tideway.webp">
    <img width="1280" alt="Watch Making Tideway. A wireframe jet ski turns into a rendered game scene beside the Sydney Opera House." src="docs/images/making-tideway.jpg">
  </picture>
</a>

**[Play free on Mac](#play-on-a-mac)** · **[The 1-day build](https://gogoduck912.github.io/blog/making-tideway/one-day/)** · **[12s uncut gameplay](https://youtu.be/Jns5eFptGW0)** · **[60s making-of film](https://youtu.be/uHut1D5Qumg)** · **[Interactive story](https://gogoduck912.github.io/blog/making-tideway/)**

**I built a playable Sydney Harbour in one day.** The first 14.4 km race ran from Darling Harbour to Manly. [See day one next to today’s free Mac release](https://gogoduck912.github.io/blog/making-tideway/one-day/#build).

Press `Return` on a ferry and you’re on a jet ski. Jump a wake beside the Opera House, race from Circular Quay to Manly or ride west to Olympic Park. Pick from **60 launch points** and **15 courses**. The harbour runs offline. [Watch me take over the in-game trailer mid-jump (9s)](https://www.youtube.com/shorts/owgcOZqYSMU).

**Real time on my MacBook Pro** · M1 Pro, 16 GB, Metal, 1280 × 720 window. Three runs per preset from the Sydney Cove ferry to the jet ski averaged **42.8 fps on Sport** and **33.2 fps on Balanced**. The separate [uncut capture](https://youtu.be/Jns5eFptGW0) ran at about 40 fps with inputs replayed. [All six tests and frame times](https://gogoduck912.github.io/blog/making-tideway/#realtime).

**The full ride to Manly** · On a separate 12.35 km trip from Circular Quay, my 16 GB M1 Pro averaged **40.9 fps at 720p on Balanced**. Cruise mode handled the steering and cameras. [Pick one of 37 markers and see the frame rate](https://gogoduck912.github.io/blog/making-tideway/one-day/#ride) or [watch all 10:25 uncut](https://www.youtube.com/watch?v=SXJSf65AO_k).

I built Tideway with **Astra + Fable (Codex + Claude), Blender and Godot 4.5.1**. The map uses real-world metres and **77,764 building footprints**. I used Blender’s Python API for an editable harbour scene. Godot handles the water, traffic, races and rider. [How the map works](https://gogoduck912.github.io/blog/making-tideway/#layers).

A single-player game by [Peike Li](https://gogoduck912.github.io/) with AI assistance in programming, artwork and testing.

[Controls](docs/CONTROLS.md) · [Build from source](docs/BUILD.md) · [Release files](https://github.com/GoGoDuck912/Tideway/releases/tag/v0.15.0) · [Press sheet (PDF)](https://gogoduck912.github.io/blog/making-tideway/media/Tideway-Press-Sheet.pdf) · [Press kit (146 MB)](https://github.com/GoGoDuck912/Tideway/releases/download/v0.15.0/Tideway-Press-0.15.0.zip) · [Credits](THIRD_PARTY_NOTICES.md)

## Play on a Mac

Download [`Tideway-0.15.0-macOS-arm64.zip`](https://github.com/GoGoDuck912/Tideway/releases/download/v0.15.0/Tideway-0.15.0-macOS-arm64.zip), extract it and open **Tideway.app**. The Mac download includes the entire harbour. It runs offline on Apple silicon and uses Metal. Allow 5 GB for the download, the extracted game and the shader cache.

The app is signed locally and has no Apple notarisation. If macOS blocks it, use the source instructions below. The first launch can take several minutes while Metal compiles shaders. Start with **Balanced** or choose **Sport** for a higher frame rate. Use `]` to change the graphics preset.

**First ride** · Press `F3` on the title screen for a ferry tour. See a bay you like? Press `Return` to ride there. Hold `W` to accelerate, steer with `A` and `D`, then tap `G` above 25 km/h to jump.

**Prefer to pick a spot?** Press `3` for Explore, select a launch point with `←` or `→` and press `Return`. Press `B` to switch to windsurfing. On a board, use `Z` to tack or `X` to gybe.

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

**Take over the in-game trailer** · Press `Shift+P` at the title screen. Skip to a riding shot with `←` or `→` and press `Return` mid-jump. [Compare the two captures](https://gogoduck912.github.io/blog/making-tideway/one-day/#takeover) · [Watch the 38s walkthrough](https://www.youtube.com/watch?v=5vTLgayQIDg)

For a longer trip, choose **Ferry tour** on the title screen. Skip between 19 chapters, walk the deck in the final chapter or press `Return` to ride nearby. Both journeys use the same world as the game.

## I pressed jump once. My jet ski left the water twice.

I replayed the same steering and throttle without touching the jump key. The first jump was still there. A wave had lifted the hull about **57 cm** above the water. The second jump, about **60 cm** high, disappeared.

[![A jet ski airborne beside the Sydney Opera House. Compare two rides.](docs/images/jump.jpg)](https://gogoduck912.github.io/blog/making-tideway/#trial)

[Watch both jumps in one 12-second clip](https://www.youtube.com/shorts/bAk3D5-iq6g) · [Scrub both runs side by side](https://gogoduck912.github.io/blog/making-tideway/#trial) · [Read the takeoff code](https://github.com/GoGoDuck912/Tideway/blob/v0.15.0/game/harbour.gd#L2124-L2168)

In [Making Tideway](https://gogoduck912.github.io/blog/making-tideway/), switch between [street maps and seabed depths](https://gogoduck912.github.io/blog/making-tideway/#layers), [lift the Opera House roof](https://gogoduck912.github.io/blog/making-tideway/#model) and [change the angle between two sets of waves](https://gogoduck912.github.io/blog/making-tideway/#water). The experiments run in your browser.

## Run from source

This repository contains the game code, shaders and Python asset tools. The installer fetches a separate harbour data pack from the matching release.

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

Map data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) under [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). Harbour depths adapted from [Wilson & Power (2018)](https://doi.org/10.1594/PANGAEA.885014) under [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). Sydney Opera House mesh adapted from [Nick Reinhardt's model](https://sketchfab.com/3d-models/sydney-opera-house-317b2d540f0a4f7e8d87dd3b0372712d) under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Full credits are available in the game with `F1`.

Tideway is a game. Its routes, water depths, buildings and boat movements are approximate. Never use it for navigation.
