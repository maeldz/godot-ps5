#!/usr/bin/env bash
# Builds the Docker image once, then runs build.sh in a container. Everything compiled lives in the
# named volume godot-ps5-work, so later runs are incremental (the first one takes 20-40 minutes).
#
#   bash run.sh                                  runtime app: runs the .pck named in /data/GodotPS5/launch.txt
#   TITLE_ID=PPSA90001 CONTENT_TAIL=MYGAME0000000001 BUNDLED_PCK=MyGame.pck bash run.sh   (name: the project's)
#                                                game app: runs /app0/assets/godot/MyGame.pck
#
# BUILD_JOBS (default 4), BUILD_CPUS (default 4) and BUILD_MEMORY (default 6g) cap the build;
# WORK_VOLUME names the Docker volume of the build tree (default godot-ps5-work).
# MODULE_SDK sets the SDK version the app reports to the system (default 0x02000009).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
docker image inspect godot-ps5 >/dev/null 2>&1 || docker build --platform linux/amd64 -t godot-ps5 "$here"
exec docker run --rm --platform linux/amd64 --cpus "${BUILD_CPUS:-4}" --memory "${BUILD_MEMORY:-6g}" \
  -v "${WORK_VOLUME:-godot-ps5-work}":/work \
  -v "$here":/repo \
  -e TITLE_ID -e CONTENT_TAIL -e TITLE_NAME -e BUNDLED_PCK -e GODOT_TARGET -e BUILD_JOBS -e MODULE_SDK \
  godot-ps5 bash /repo/build.sh
