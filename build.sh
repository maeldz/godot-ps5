#!/usr/bin/env bash
# Godot 4.7.2 for PS5 homebrew. Runs inside the container (see run.sh).
#
# Builds the platform port in port/ (imported from Yahballon/tmp_lap, the engine of PS5_Godot v0.2.10)
# against upstream Godot, with the module set "game" (2D and 3D, both physics engines, Vorbis/Ogg, WebP, regex,
# WebSocket + mbedTLS, noise). Output: out/<TITLE_ID>.zip, an app folder for /data/homebrew.
set -euo pipefail
W=/work
REPO=/repo
DEVBRIDGE_URL=https://github.com/Yahballon/PS5-DevBridge.git
DEVBRIDGE_COMMIT=ce6178ed7b7668a4686e5368971ca567b33d394b
GODOT_TAG=4.7.2-stable

TITLE_ID=${TITLE_ID:-PPSA99860}
CONTENT_TAIL=${CONTENT_TAIL:-GODOTPS5RUNTIME0}   # 16 characters
TITLE_NAME=${TITLE_NAME:-}   # default: the bundled project's name, or "Godot PS5"
JOBS=${BUILD_JOBS:-4}
BUNDLED_PCK=${BUNDLED_PCK:-}
GODOT_TARGET=${GODOT_TARGET:-template_release}
OTHER_TARGET=$([[ $GODOT_TARGET == template_release ]] && echo template_debug || echo template_release)
[[ $TITLE_ID =~ ^PPSA[0-9]{5}$ ]] || { echo "TITLE_ID must be PPSA + 5 digits" >&2; exit 1; }
[[ ${#CONTENT_TAIL} == 16 ]] || { echo "CONTENT_TAIL must be 16 characters" >&2; exit 1; }
if [[ -z $TITLE_NAME ]]; then
  if [[ -n $BUNDLED_PCK && -f $REPO/games/$BUNDLED_PCK ]]; then
    TITLE_NAME=$(python3 $REPO/scripts/pck_name.py $REPO/games/$BUNDLED_PCK)
  else
    TITLE_NAME="Godot PS5"
  fi
fi
echo "title name: $TITLE_NAME"

step() { printf '\n==> %s\n' "$*"; }

fetch() {   # fetch <dir> <url> <commit>: shallow checkout of one commit
  if [[ "$(git -C "$1" rev-parse HEAD 2>/dev/null)" != "$3" ]]; then
    rm -rf "$1" && git init -q "$1"
    git -C "$1" fetch -q --depth 1 "$2" "$3"
    git -C "$1" checkout -q FETCH_HEAD
  fi
}

step "sources"
fetch $W/devbridge-src $DEVBRIDGE_URL $DEVBRIDGE_COMMIT
if [[ ! -f $W/godot/SConstruct ]]; then
  git clone -q --depth=1 --branch $GODOT_TAG https://github.com/godotengine/godot.git $W/godot
fi
if [[ ! -d $W/devbridge/templates ]]; then
  rsync -a $W/devbridge-src/ $W/devbridge/
  # zlib.net/fossils is gone: same release from GitHub.
  sed -i 's|https://zlib.net/fossils/|https://github.com/madler/zlib/releases/download/v1.3.2/|g' \
    $W/devbridge/templates/simple-calc/tools/setup-native-dependencies.sh
fi

step "port"
rsync -a --delete $REPO/port/ $W/godot-ps5/
# A game app keeps its files (logs, user://, config) in /data/<TITLE_ID>; the runtime app keeps the
# shared /data/GodotPS5, where it also finds the packs it runs.
DATA_ROOT=/data/GodotPS5
GAME_APP=0
if [[ -n $BUNDLED_PCK ]]; then
  DATA_ROOT=/data/$TITLE_ID
  GAME_APP=1
  grep -rlF /data/GodotPS5 $W/godot-ps5/engine $W/godot-ps5/native $W/godot-ps5/scripts \
    | xargs sed -i "s|/data/GodotPS5|$DATA_ROOT|g"
fi
echo "data folder $DATA_ROOT"
# The engine patches write that folder into Godot's own sources: start them from a clean tree.
git -C $W/godot checkout -q -- .
if [[ -n $BUNDLED_PCK ]]; then
  # Game app: run the bundled pack, ignore launch.txt.
  python3 - "$BUNDLED_PCK" <<'PY'
import sys
from pathlib import Path
p = Path('/work/godot-ps5/native/gles3_canvas_main.cpp')
s = p.read_text()
a = 'constexpr char bundled[]="/app0/assets/godot/visual-smoke.pck";'
assert s.count(a) == 1
s = s.replace(a, f'constexpr char bundled[]="/app0/assets/godot/{sys.argv[1]}";')
a = '    const bool external=!requested.empty() &&'
assert s.count(a) == 1
s = s.replace(a, '    const bool external=false && !requested.empty() &&')
p.write_text(s)
print('bundled pack', sys.argv[1])
PY
fi

step "SDK + OpenGL"
prefix=$(bash $W/godot-ps5/gpu-probe/fetch-mirrored-opengl-sdk.sh $W/ps5-gpu-opengl)
env PS5_OPENGL_PREFIX="$prefix" bash $W/devbridge/templates/simple-calc/tools/prepare-opengl.sh
SDK=$W/devbridge/templates/simple-calc/.deps/native/ps5-payload-sdk
test -s "$SDK/target/lib/libSceAudioOut.so"

step "engine ($GODOT_TARGET, scons -j$JOBS)"
env GODOT_TARGET=$GODOT_TARGET GODOT_SOURCE=$W/godot PS5_PAYLOAD_SDK=$SDK PS5_CLANG=clang-18 BUILD_JOBS=$JOBS \
    GODOT_MODULE_SET=game GODOT_PS5_GLES3_ARCHIVES=1 GODOT_PS5_DISPLAY_EXPERIMENT=1 GODOT_PS5_NATIVE_GLES3=1 \
    GODOT_PS5_M17_PHASE_PROFILE=1 GODOT_PS5_M24_RENDER_STAGES=1 GODOT_PS5_M25_VIEWPORT_STAGES=1 \
    GODOT_PS5_AUDIOOUT=1 GODOT_PS5_GAME_APP=$GAME_APP \
    bash $W/godot-ps5/scripts/build-engine.sh
# package_static_engine.py takes every *ps5.*.a under bin/: keep only this target's archives there.
mkdir -p $W/stash-$OTHER_TARGET
find $W/godot/bin -name "*.ps5.$OTHER_TARGET.*.a" -exec mv -f {} $W/stash-$OTHER_TARGET/ \; 2>/dev/null || true
find $W/stash-$GODOT_TARGET -name "*.a" -exec mv -f {} $W/godot/bin/ \; 2>/dev/null || true
python3 $W/godot-ps5/scripts/package_static_engine.py $W/godot $W/engine-archives.zip --min-archives 8
grep -E 'MODULE_(VORBIS|WEBP|GODOT_PHYSICS_3D|REGEX|WEBSOCKET|NOISE)_ENABLED' $W/godot/modules/modules_enabled.gen.h

step "stage app $TITLE_ID"
APP=$W/app
rm -rf $APP
cp -a $W/devbridge/templates/simple-calc $APP
mkdir -p $APP/assets/godot
python3 $W/godot-ps5/scripts/stage_native_link.py --godot $W/godot --app $APP \
    --entry $W/godot-ps5/native/gles3_canvas_main.cpp
if [[ -z $BUNDLED_PCK ]]; then
  # Runtime app: the sample is what runs when /data/GodotPS5/launch.txt names no pack.
  cp $REPO/samples/hello-3d/hello-3d.pck $APP/assets/godot/visual-smoke.pck
elif [[ -f $REPO/games/$BUNDLED_PCK ]]; then
  cp $REPO/games/$BUNDLED_PCK $APP/assets/godot/
else
  echo "games/$BUNDLED_PCK not found: add it to assets/godot/ yourself (tools/make_exfat_image.sh does)"
fi
python3 $REPO/scripts/stage_app.py --work $W --app $APP --title-id "$TITLE_ID" \
    --content-tail "$CONTENT_TAIL" --title-name "$TITLE_NAME"
# MODULE_SDK overrides the SDK version the app reports to the system (default 0x02000009).
sed -i "s/^module_sdk=.*/module_sdk=${MODULE_SDK:-0x02000009}/" $APP/tools/build.sh
grep '^module_sdk=' $APP/tools/build.sh
# Import stubs for system modules the SDK has none for (stubs/README.md).
mkdir -p $APP/stubs
extra=""
for c in $REPO/stubs/*.c; do
  n=$(basename "$c" .c)
  clang-18 --target=x86_64-pc-freebsd -fPIC -shared -nostdlib -fuse-ld=lld -Wl,-soname,$n.sprx -o $APP/stubs/$n.so "$c"
  extra+=" stubs/$n.so"
done
sed -i "s|^APP_IMPORT_STUBS :=.*|&$extra|" $APP/GNUmakefile
grep '^APP_IMPORT_STUBS' $APP/GNUmakefile

step "link + sign"
make_app() { (cd $APP && env PS5_CLANG=clang-18 USE_CCACHE=0 BUILD_JOBS=$JOBS make USE_CCACHE=0 BUILD_JOBS=$JOBS app); }
# The first link can fail on a weak TLS symbol; tmp_lap's resolve_weak_tls.py fixes the build script.
make_app 2>&1 | tee $W/link.log || {
  test -s $APP/build/llvm-pie.elf
  python3 $W/godot-ps5/scripts/resolve_weak_tls.py --elf $APP/build/llvm-pie.elf --build-sh $APP/tools/build.sh
  make_app 2>&1 | tee -a $W/link.log
}
mkdir -p $REPO/out && cp $APP/dist/*.zip $REPO/out/
echo "BUILD_OK $(ls $REPO/out)"
