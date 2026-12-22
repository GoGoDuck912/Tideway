# Build and verification

Run these commands from the repository root. The engine target is [Godot 4.5.1 Standard](https://godotengine.org/download/archive/4.5.1-stable/) with the Forward+ renderer. The app was tested on an Apple M1 Pro Mac with 16 GB of unified memory and Metal. Other GPUs and operating systems have not been validated.

The included Python tools require Python 3.9 or later and use only the standard library.

## Install the harbour

The code and the Sydney Harbour data have the same version number. The [`v0.15.0` release](https://github.com/GoGoDuck912/Tideway/releases/tag/v0.15.0) contains [`Tideway-Harbour-0.15.0.zip`](https://github.com/GoGoDuck912/Tideway/releases/download/v0.15.0/Tideway-Harbour-0.15.0.zip). It is about 1.36 GiB compressed and 2.32 GiB installed. Allow at least 4 GiB free for the download and installation, plus space for Godot and its shader cache.

| Starting point | Command |
| --- | --- |
| Clone of the release repository | `python3 tools/harbour.py fetch` |
| Fork or mirror | `python3 tools/harbour.py fetch --repo OWNER/REPOSITORY` with the release host's owner and repository name |
| Local download | `python3 tools/harbour.py install /path/to/Tideway-Harbour-0.15.0.zip` |
| Check an installed copy | `python3 tools/harbour.py verify` |

Only `fetch` connects to GitHub. The installer checks the SHA-256 of the download, checks each file during extraction and moves the directory into place after all checks pass. If an existing installation differs, move `game/Harbour` aside before reinstalling. Save any local asset edits first.

You can also extract the ZIP into `game/` yourself. After extraction, `game/Harbour/city.bin` and `game/project.godot` should both exist. Keep `Harbour/.gdignore` in place so Godot reads the original data at runtime. Assets, offline credits and the geographic database belong together.

## Start the game

Open `game/project.godot` in the Godot Project Manager, then press **F5**. With the editor binary on your path, run `godot --path game` instead. On a Mac with Godot in Applications, the equivalent command is

```sh
GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
"$GODOT" --path game
```

The game checks the version and byte lengths at startup. If you launched before installing the pack, install it and choose **Check again**. Run `verify` for a complete integrity check.

### Performance and saves

- The first launch on a new GPU or after a driver update can take several minutes. Let the loading screen finish. Use **Quit** or the window close button to leave the game.
- **Sport** reduces resolution and reflection cost. **Balanced** is the default. **Cinema** adds multisampling, ambient occlusion and higher quality shadows. Use `]` to cycle the presets.
- With a reduced 3D resolution, Godot 4.5.1 can log a Metal warning about sampler LOD bias. The game continues to render. Use a smaller window to reduce the workload.
- On macOS, settings, scores and ghosts are stored in `~/Library/Application Support/Tideway/`. Back up `interface.cfg`, `harbour.json` and any `.trace` and personal time files before moving a profile. Tests use separate save directories.

## Edit or repack the world

To change a texture, a course or another installed file, keep its name and format. The runtime reads the files in `game/Harbour/` directly. The version, sizes and hashes in `game/assets.json` must match the files you distribute.

```sh
python3 tools/pack_harbour.py build/harbour
```

The packer writes a ZIP and a new `assets.json` into a fresh directory. It reads only the paths already listed in the manifest and leaves the checkout untouched. Review the generated manifest and copy it to `game/assets.json` to use the edited files. Check the offline credits against the repository notices when changing the source or licence of an asset. Run the tests and the verification command below before building the app.

For a new release, pass `--version X.Y.Z` to the packer while your project and original manifest still match. Update `config/version` in `game/project.godot` when installing the new manifest. The download command expects the ZIP under the tag `vX.Y.Z` with its generated filename. Keep the ZIP outside Git. Different versions of the compression library may produce different archive hashes, so distribute the exact ZIP that produced the manifest.

## Run the tests

The Python tests work without the data pack or Godot.

```sh
python3 -m unittest discover -s tests
```

Install the pack before running the Godot integration test. Replace `godot` with `"$GODOT"` if you set the shell variable above.

```sh
python3 tools/harbour.py verify
godot --headless --path game --audio-driver Dummy --script "$PWD/tests/smoke.gd"
```

The integration test loads the real race scene, checks launches and events, and exits with a nonzero status on failure. A headless run cannot check the Metal renderer. For a visual check, run the game, open **Manly Passage**, look for the Opera House and ferry wakes, and try switching craft in **Explore**.

## Build an Apple Silicon app

Install the standard 4.5.1 export templates in Godot and the Apple command line tools or Xcode. The builder uses `lipo`, `plutil` and `codesign`. The default template path is `~/Library/Application Support/Godot/export_templates/4.5.1.stable/macos.zip`. Supply `--template /path/to/macos.zip` to use a separate copy.

```sh
python3 tools/build_macos.py build/Tideway.app \
  --godot /Applications/Godot.app/Contents/MacOS/Godot \
  --archive build/Tideway-0.15.0-macOS-arm64.zip
codesign --verify --deep --strict build/Tideway.app
```

Use fresh output paths. Omit `--archive` to build just the application. The script validates the Godot version, the official macOS release runtime and the installed data. It packs the scripts and shaders into `Tideway.pck` and copies the world to `Contents/Resources/Harbour` so the renderer can seek directly into the tile archives. It signs the bundle ad hoc for local use. Publishing a notarised build requires a separate Apple Developer ID signing process.

## Where the game lives

| Area | Entry point |
| --- | --- |
| Loading screen and asset checks | [start.gd](../game/start.gd) and [assets.gd](../game/assets.gd) |
| Frame loop, world and camera | [harbour.gd](../game/harbour.gd) and [tideway.gd](../game/tideway.gd) |
| Race rules, cruise, cups and records | [scripts/events](../game/scripts/events) |
| Shoreline streaming and boat traffic | [scripts/harbour](../game/scripts/harbour) and [scripts/traffic](../game/scripts/traffic) |
| Water, wake and rider simulation | [scripts/water](../game/scripts/water) and [scripts/rider](../game/scripts/rider) |
| Menus, camera controls and gamepads | [scripts/ui](../game/scripts/ui) and [scripts/input](../game/scripts/input) |
| Materials, lighting and effects | [shaders](../game/shaders) and [scripts/scene](../game/scripts/scene) |
| Sound and the harbour film | [scripts/audio](../game/scripts/audio) and [film.gd](../game/film.gd) |

World distances are in metres. Positive X runs east, positive Z runs south and Y is elevation. See `game/Harbour/Geography/README.md` after installation for the map projection and layer schema.

When editing the game, keep the `.uid` files beside their scripts and shaders. The app builder includes GDScript under `game/scripts/`, shader sources under `game/shaders/` and the root files listed in [build_macos.py](../tools/build_macos.py). Check that list if you add a new resource type.
