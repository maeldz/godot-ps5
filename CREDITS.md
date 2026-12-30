# Credits

The PS5 platform port in `port/` is YAHBALLON's, and almost all of the rest of the work is
from the people and projects below. Thank you.

## Engine and port

- **[Godot Engine](https://godotengine.org)**: Juan Linietsky, Ariel Manzur and the Godot Engine
  contributors. MIT. Built from `4.7.2-stable`.
- **YAHBALLON**:
  - [PS5_Godot](https://github.com/Yahballon/PS5_Godot): Godot 4.7.2 on PS5 (GLES3 / Compatibility), the
    port this builds on;
  - [tmp_lap](https://github.com/Yahballon/tmp_lap): the port's sources, imported unchanged into `port/`
    from `homebrew/godot-ps5` at the M26 commit `39edf0e`, and its CI build, which `build.sh` follows;
  - [PS5-DevBridge](https://github.com/Yahballon/PS5-DevBridge): the app template, packaging and signing
    (commit `ce6178e`).
- **BlackBearReloaded**: JB-STORE-ProsperoUI (native build tooling, graphics platform, runtime), from which
  PS5-DevBridge derives, and the original `ps5-opengl` SDK.
- **[KernelForgeLabs/ps5-opengl-sdk-mirror](https://github.com/KernelForgeLabs/ps5-opengl-sdk-mirror)**:
  archival mirror of the PS5 OpenGL SDK v1.0.2, fetched at build time with pinned hashes.
- **[ps5-payload-dev](https://github.com/ps5-payload-dev)**: the PS5 payload [SDK](https://github.com/ps5-payload-dev/sdk)
  and [elfldr](https://github.com/ps5-payload-dev/elfldr).
- **FGG-XSense / Ghostcontrol research**: the controller bridge in PS5-DevBridge derives from it.
- **ProsperoEden** (BlackBearReloaded) and **[XPSemu](https://github.com/ZiZc3/XPSemu)**: how the DualSense's
  HD haptics are reached (the pad's vibration audio port, type 10, with the pad in vibration mode 1); the
  port's haptics bus is its own code.
- **[zlib](https://github.com/madler/zlib)**: Jean-loup Gailly and Mark Adler (release download used by the
  native dependencies).

## Console tools

- **[ShadowMount+](https://github.com/drakmor/ShadowMountPlus)** by drakmor: mounts the exFAT images and
  registers the titles.
- **[ProsperoMgr](https://github.com/notmaj0r/ProsperoMgr)** by notmaj0r: the file API `tools/prospero_upload.py`
  uses.

## Sample assets

- **[Godot TPS demo](https://github.com/godotengine/tps-demo)**: the tile materials, effect textures and
  sounds in `samples/godots-playground/tps/`, © 2018 Juan Linietsky, Fernando Miguel Calabró, CC-BY 3.0
  (some of the level's materials were provided by GameTextures.com).
- **Godot logo**: Andrea Calabró, CC BY 4.0 (`samples/godots-playground/ps5_art/`).

## This repository

- The commits on `port/` after the import, the build script, tools, `addons/ps5_keyboard`, `samples/hello-3d` and
  `samples/godots-playground`: maeldz.

## Licences

- Godot: MIT.
- The port: MIT, with GPL-3.0-or-later files under per-file SPDX notices.
- PS5-DevBridge, tmp_lap and PS5_Godot: GPL-3.0 at the repository root.
- This repository: GPL-3.0-or-later. Files with an MIT SPDX header (addon, sample, tools) are MIT.
