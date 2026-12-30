#!/usr/bin/env bash
# Rebuild the island's baked lighting: export the static geometry from the game, then let the editor bake it.
# Needs a GPU editor (Forward+ for the bake); takes about a minute.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT=${GODOT:-godot}
rm -f level/island.exr level/island.lmbake
"$GODOT" --headless --path . -- --export-level
AUTOBAKE=res://level/island.tscn "$GODOT" -e --path . --rendering-method forward_plus
# no BC6H: the lightmap is kept as RGBE9995, a core GLES3 format (BPTC support isn't known on the PS5 driver)
sed -i.bak 's/^compress\/hdr_compression=.*/compress\/hdr_compression=0/' level/island.exr.import && rm -f level/island.exr.import.bak
"$GODOT" --headless --path . --import
ls -la level/
