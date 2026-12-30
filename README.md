# Godot PS5

Godot 4.7.2 for PS5 homebrew. It sets out to be the most complete community port of Godot to the PS5:
the whole engine a game needs, 2D and 3D, built reproducibly from pinned sources, with the tools to ship a
Godot game as its own app on the home screen. Its showcase is [Godot's Playground](#godots-playground), a
small 3D game that puts every DualSense feature the port reaches to use.

> **Homebrew only.** This runs on a jailbroken PS5 you own, through the community payload SDK. It is not
> affiliated with or endorsed by Sony Interactive Entertainment, and no Sony SDK, firmware or proprietary
> file is in this repository. For the PlayStation Store you need Sony's approval and the official Godot
> console port (W4 Consoles, now with the Godot Foundation).

<p>
<img src="docs/screenshots/playground-title.jpg" width="49%"> <img src="docs/screenshots/playground-statue.jpg" width="49%">
</p>

## What it adds

[PS5_Godot](https://github.com/Yahballon/PS5_Godot) by YAHBALLON brought Godot 4.7.2 to the PS5 (GLES3 /
Compatibility renderer on the community PS5 OpenGL stack). Its release build is 2D only (`disable_3d`, no
modules beyond GDScript and text). This repository carries that platform port in [`port/`](port) (imported
from [tmp_lap](https://github.com/Yahballon/tmp_lap) at the M26 commit, the source of PS5_Godot v0.2.10;
our changes are ordinary commits on top) and builds it with the same toolchain, adding:

- **Module set `game`** (`GODOT_MODULE_SET=game` in [build-engine.sh](port/scripts/build-engine.sh)): every
  module a shipped game uses, each one checked on PS5 hardware by `samples/module-check`:
  - rendering and scenes: 2D and 3D, VisualShader, CSG, GridMap, glTF and FBX loaded at run time;
  - physics and navigation: Godot Physics 2D and 3D, Jolt Physics, navigation 2D and 3D;
  - audio and video: Ogg Vorbis, MP3, interactive music (playlists, interactive streams), Theora video;
  - images loaded at run time: PNG, WebP, JPG, SVG, BMP, TGA, DDS, KTX, HDR, Basis Universal, and S3TC/BC
    decoding on the CPU;
  - text: the full text server (HarfBuzz, ICU, Graphite: Arabic, Hebrew, Indic scripts, word breaks), FreeType,
    MSDF fonts;
  - network: WebSocket, HTTPS (mbedTLS), ENet and high-level multiplayer, JSON-RPC, UPnP, the WebRTC API
    (a WebRTC GDExtension is needed for real connections);
  - and RegEx, noise, ZIP.
- **Thread stacks**: the console gives a new thread 64 KiB of stack, where desktops give 8 MiB. Every engine
  thread now gets 4 MiB ([threads_ps5.cpp](port/engine/platform/ps5/threads_ps5.cpp), through the link's
  `--wrap=pthread_create`); with 64 KiB, Jolt's physics jobs crashed the game at random.
- **Crash report**: a crash writes the signal, the faulting address and a backtrace to the title's
  `gles3-stderr.log`, with the anchor address that maps them to the linked ELF.
- **System events**: the PS button menu (or any system UI) over the game sends
  `NOTIFICATION_APPLICATION_FOCUS_OUT`, and `FOCUS_IN` once it closes, as a desktop window losing focus
  does: pause there. Opening another game closes this one (the PS5 keeps no game suspended in the
  background), so a game gets no resume; other system events are logged as `SYSTEM_EVENT`.
- **Release engine** (`template_release`, no engine debug checks) by default. `GODOT_TARGET=template_debug`
  builds the debug engine.
- **Clean boot**: the system splash (your `pic1`) stays up until Godot's first frame, and the boot frame is
  black instead of the port's blue test colour ([gles3_canvas_main.cpp](port/native/gles3_canvas_main.cpp)).
- **Game apps**: `BUNDLED_PCK=MyGame.pck` builds an app that runs `/app0/assets/godot/MyGame.pck` with your
  own title id and name, instead of the runtime that reads `/data/GodotPS5/launch.txt`.
- **Tools**: a raw exFAT image for ShadowMount+, PS5 home-screen art (icon, background, splash as BC7
  DDS), and an upload script for ProsperoMgr.
- **PS5 system services** (see [Native features](#native-features)): the system keyboard, DualSense rumble,
  light bar and motion sensors, the signed-in user and system toasts.
- **`addons/ps5_keyboard`**: cross on a focused `LineEdit` opens the system keyboard, with an on-screen
  keyboard of its own as the fallback.
- **`samples/hello-3d`**: a small 3D scene with physics, pad control, audio, the DualSense and the keyboard.
- **`samples/module-check`**: one check per module (images and an MP3 decoded from bytes, a GLB loaded, a
  Theora video, a navigation path, a Jolt body falling and sleeping, a local ENet connection, an HTTPS request
  and more), shown on screen and written to `user://module_check.log`, followed by the system events it gets
  and a haptics test on the face buttons.
- **`samples/godots-playground`**: *Godot's Playground*, a small island where the Godot robot runs, jumps,
  hovers and punches crates for gears, with one station for each thing the DualSense does: an R2 spring that
  stiffens as you wind it, footsteps that rumble differently on sand, planks, metal and ice, a tilt maze on
  the motion sensors, a balloon you blow up through the microphone, a radio that plays from the controller's
  speaker (touchpad click for the next tune), a chalkboard you draw on with the touchpad, light-bar tiles that
  play notes, and a sign you write your name on with the system keyboard. The island is made in code; its
  static part is lightmapped (`tools/bake.sh` exports it to `level/island.tscn` and has the editor bake it), and
  its metal surfaces, effects and a few sounds come from the [TPS demo](https://github.com/godotengine/tps-demo)
  (`tps/`, CC-BY 3.0). The music and the other sounds are synthesized by `tools/make_audio.gd`.
  `tools/test_play.tscn` checks the gameplay headless.

<p>
<img src="docs/screenshots/playground-metal.jpg" width="49%"> <img src="docs/screenshots/playground-maze.jpg" width="49%">
</p>

## Status

| | |
|---|---|
| Renderer | Compatibility (GLES3) only. Forward+ / Mobile need Vulkan, which is not available here. |
| 3D, 3D physics | working (see [Godot's Playground](#godots-playground)); Godot Physics or Jolt |
| Audio | AudioOut driver of the port; Ogg Vorbis, MP3 and WAV |
| Input | DualSense: buttons, sticks, triggers, rumble, light bar, adaptive triggers (modes 0-3), touchpad, accelerometer, gyroscope, speaker, microphone and HD haptics. |
| Text | full text server: HarfBuzz shaping, bidi, ICU (Arabic, Hebrew, Indic scripts) |
| Network | HTTPS (`HTTPRequest`, mbedTLS), WebSocket and ENet, confirmed on hardware |
| Video | Theora (`.ogv`) through `VideoStreamPlayer` |
| System | focus out / in under the system UI, confirmed on hardware |
| Not available | trophies, PSN, system save data, HDR output, C# |
| Performance | depends on draw calls and shadows; keep both in check for 60 fps. |

## Native features

Through Godot's own APIs, so the same code runs on other platforms:

| Feature | API |
|---|---|
| System keyboard (`sceImeDialog`) | `LineEdit` / `TextEdit` open it when editing starts (`LineEdit.edit()`, or cross with the addon). Done types the text into the field and submits a `LineEdit`; cancel leaves it unchanged. `DisplayServer.has_feature(FEATURE_VIRTUAL_KEYBOARD)` turns false if the system refuses the dialog. |
| Rumble | `Input.start_joy_vibration(0, weak, strong, duration)` |
| Adaptive triggers | `PS5.trigger_feedback(PS5.TRIGGER_L2, position, strength)`, `trigger_weapon`, `trigger_vibration`, `trigger_off`. `PS5.trigger_effect(trigger, mode, params)` sets any mode with its raw parameter bytes and returns the system's status. The console refuses the multi-position and slope modes (4, 5 and 6, `0x80920001`, whatever SDK version the app reports); `trigger_slope` and `trigger_feedback_zones` approximate them with feedback. |
| Touchpad | `PS5.get_touchpad()`: up to two fingers, `{"id", "position"}` with positions 0-1; the click is `JOY_BUTTON_TOUCHPAD` |
| Pad speaker | Anything on the `PadSpeaker` bus plays from the DualSense. The engine creates that bus if the project has none, mutes it on the TV and captures it for the pad. |
| HD haptics | Anything on the `Haptics` bus drives the DualSense's two actuators: the left channel the left one, the right channel the right one (a low sine is a heavy thud, a higher one a light buzz, short bursts a texture). The engine creates the bus as it does `PadSpeaker`. While the bus plays the pad is in its haptics mode, and `Input.start_joy_vibration` has no effect; 0.3 s after it falls silent the pad is back on the classic motors. |
| Microphone | `AudioStreamMicrophone` (project setting `audio/driver/enable_input`): the pad's microphone, or a headset plugged into it. |
| Light bar | `Input.set_joy_light(0, color)` |
| Accelerometer, gyroscope | `Input.set_joy_motion_sensors_enabled(0, true)`, then `Input.get_joy_accelerometer(0)` / `get_joy_gyroscope(0)` |

And a `PS5` singleton for what Godot has no API for (it exists only on the console, so look it up):

```gdscript
var ps5 = Engine.get_singleton("PS5") if Engine.has_singleton("PS5") else null
if ps5:
    print(ps5.get_user_name(), " ", ps5.get_user_id())
    ps5.notify("Saved")          # a system toast
```

Saves use `user://`: plain files that stay between runs. A game app keeps all its files in its own
folder, `/data/<TITLE_ID>/` (`user://` is `/data/<TITLE_ID>/userdata/`, the logs are next to it); the
runtime app keeps the shared `/data/GodotPS5/`, with `user://` in `userdata/<project name>/`. Native
system save data (`sceSaveData`) is not available: the save data service refuses a homebrew process
(what was tried is in [docs/savedata.md](docs/savedata.md)). Trophies need a trophy pack signed by Sony.

## Roadmap

These are the steps towards a complete port. Each item lands once it works on hardware.

- [ ] The multi-position and slope trigger modes (4, 5, 6): the console refuses them to homebrew.
- [ ] Native system save data: the service refuses homebrew processes ([docs/savedata.md](docs/savedata.md)).
- [ ] Performance: profile the GLES3 path and batch draw calls; a performance guide for 3D games.
- [ ] CI: the build in GitHub Actions with release artifacts, as tmp_lap does.

Contributions and hardware reports are welcome: please open an issue with the console firmware, the log
files and what you ran.

## Build

You need Docker (amd64 emulation works on Apple Silicon) and about 10 GB of disk. The first build takes
20 to 40 minutes, and later ones are incremental.

```sh
# Runtime app PPSA99860 "Godot PS5": runs the pack named in /data/GodotPS5/launch.txt (Godot 4 .pck under
# /data/GodotPS5/games/), or the bundled hello-3d sample when there is none.
bash run.sh

# An app for your game: put MyGame.pck in games/ (or add it later with tools/make_exfat_image.sh).
TITLE_ID=PPSA90001 CONTENT_TAIL=MYGAME0000000001 BUNDLED_PCK=MyGame.pck bash run.sh
```

The app is in `out/<TITLE_ID>.zip`. `TITLE_ID` is `PPSA` and 5 digits, and `CONTENT_TAIL` has 16 characters.
The name on the home screen is the project's own (`application/config/name`, read from the pack);
`TITLE_NAME="..."` sets another.
`BUILD_JOBS`, `BUILD_CPUS` and `BUILD_MEMORY` cap the build (default 4 / 4 / 6g).

What `build.sh` does:

1. fetches [PS5-DevBridge](https://github.com/Yahballon/PS5-DevBridge) at a pinned commit and upstream Godot
   `4.7.2-stable` (unmodified: everything PS5-specific is in `port/`);
2. sets up the [PS5 payload SDK](https://github.com/ps5-payload-dev/sdk) and the PS5 OpenGL SDK through the
   port's own scripts;
3. builds `port/` against Godot: the engine archives, stages the app and links and signs it.

> The PS5 OpenGL SDK is fetched at build time from an archival mirror
> ([KernelForgeLabs/ps5-opengl-sdk-mirror](https://github.com/KernelForgeLabs/ps5-opengl-sdk-mirror)), because
> the original release is gone. The port's script checks the pinned SHA-256 of the archive and of every
> file. Its provenance is not verified beyond that, so it is not redistributed here.

## Export your game

1. Use the **Compatibility** renderer, and add an export preset (any desktop platform) with the custom
   feature `ps5`. Export it as a pack: `godot --headless --export-pack PS5 MyGame.pck`.
2. Turn shadows off on the PS5 (`OS.has_feature("ps5")`), and keep draw calls low.
3. For text fields, add `addons/ps5_keyboard/ps5_keyboard.gd` as an autoload.

## Install on the console

**Quick test with the runtime.** Install `out/PPSA99860.zip` in `/data/homebrew/`, put your pack in
`/data/GodotPS5/games/`, and write its file name in `/data/GodotPS5/launch.txt`. The logs are
`/data/GodotPS5/gles3-{runtime,stdout,stderr}.log`.

**Your own app.** This uses a raw exFAT image that [ShadowMount+](https://github.com/drakmor/ShadowMountPlus)
mounts and registers:

```sh
unzip out/PPSA90001.zip -d build/app
# icon, background (an image or a colour) and splash logo: PNG, JPG, WebP or SVG
godot --headless --script tools/make_home_art.gd -- build/app/PPSA90001/sce_sys icon.svg "#202830" logo.svg
tools/make_exfat_image.sh build/app/PPSA90001 MyGame.pck build/MyGame.exfat
python3 tools/prospero_upload.py <console-ip> build/MyGame.exfat /data/homebrew/MyGame.exfat
```

`prospero_upload.py` talks to [ProsperoMgr](https://github.com/notmaj0r/ProsperoMgr) on port 7070. FTP or
any other file manager works too.

To test without touching the console, `tools/ps5_cycle.py` does the whole round through ProsperoMgr:
it closes the running title, uploads the image, launches the title (retrying while ShadowMount+
remounts the new image), waits for a line in a log, closes the title and prints the log:

```sh
python3 tools/ps5_cycle.py --host <console-ip> --title PPSA90001 --image build/MyGame.exfat \
    --log /data/PPSA90001/userdata/game.log --until "DONE"
```

## Godot's Playground

The screenshots at the top are from **Godot's Playground** (`samples/godots-playground`), which runs as its
own app through this build. The Godot robot explores a small island, finds gears and tries one station per
DualSense feature: adaptive triggers, rumble by surface, motion sensors, touchpad, microphone, speaker, light
bar and the system keyboard. The island is lightmapped, with materials, effects and sounds from the Godot
TPS demo. The pictures are taken on a desktop with `tools/shots.tscn`.

```sh
cd samples/godots-playground
godot --headless --export-pack PS5 "$PWD/../../games/godots-playground.pck"
cd ../.. && TITLE_ID=PPSA99863 CONTENT_TAIL=GODOTPLAYGRND001 BUNDLED_PCK=godots-playground.pck bash run.sh
```

## Credits

See [CREDITS.md](CREDITS.md). In short, this stands on Godot Engine and its contributors; on YAHBALLON's
Godot PS5 port, tmp_lap and PS5-DevBridge; on BlackBearReloaded's native tooling and PS5 OpenGL work; on
the ps5-payload-dev SDK and elfldr; and on the archive of KernelForgeLabs. ShadowMount+ (drakmor) and
ProsperoMgr (notmaj0r) are the console-side tools.

## License

GPL-3.0-or-later (see [LICENSE](LICENSE)), as are the port and DevBridge it builds on. Upstream files keep
their own SPDX notices (Godot is MIT); `port/` keeps its own LICENSE (MIT) and its GPL-3.0 files keep
their SPDX headers. The addon, sample and tools here carry MIT headers, so you can copy
them into any project.
