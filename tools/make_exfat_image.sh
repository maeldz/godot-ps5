#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Packs an app folder (the unzipped out/<TITLE_ID>.zip) and a game .pck into a raw exFAT image for
# /data/homebrew, where ShadowMount+ mounts it and registers the title. No partition table, 64 KiB
# clusters, the app at the root. macOS (hdiutil) or Linux (losetup, mkfs.exfat; needs sudo).
#
#   tools/make_exfat_image.sh <app folder> <game.pck> <out.exfat> [size MB]
#
# The pck lands in assets/godot/ under its own name: build the app with BUNDLED_PCK=<that name>.
# Optional: put icon0.png / pic0.* / pic1.* (tools/make_home_art.gd) in <app folder>/sce_sys first.
set -euo pipefail
app=$1; pck=$2; out=$3
need=$(( ($(du -sk "$app" | cut -f1) + $(du -sk "$pck" | cut -f1)) / 1024 ))
size=${4:-$(( need + need / 10 + 64 ))}
echo "image $out: ${size} MB (content ${need} MB)"
rm -f "$out"
mnt=$(mktemp -d)
if [[ $(uname) == Darwin ]]; then
  mkfile -n "${size}m" "$out"
  dev=$(hdiutil attach -imagekey diskimage-class=CRawDiskImage -nomount "$out" | awk '{print $1}' | head -1)
  newfs_exfat -v GODOTAPP -b 65536 "$dev" >/dev/null
  mount -t exfat -o nobrowse "$dev" "$mnt"
  cp -RX "$app"/. "$mnt"/
  mkdir -p "$mnt/assets/godot"
  cp -X "$pck" "$mnt/assets/godot/"
  # Finder / Spotlight metadata never goes to the console.
  find "$mnt" -name '._*' -delete
  rm -rf "$mnt/.fseventsd" "$mnt/.Spotlight-V100" "$mnt/.Trashes"
  umount "$mnt"
  hdiutil detach "$dev" >/dev/null
else
  truncate -s "${size}M" "$out"
  dev=$(sudo losetup --find --show "$out")
  sudo mkfs.exfat -n GODOTAPP -c 64K "$dev" >/dev/null
  sudo mount "$dev" "$mnt"
  sudo cp -r "$app"/. "$mnt"/
  sudo mkdir -p "$mnt/assets/godot"
  sudo cp "$pck" "$mnt/assets/godot/"
  sudo umount "$mnt"
  sudo losetup -d "$dev"
fi
rmdir "$mnt"
echo "ok $out"
