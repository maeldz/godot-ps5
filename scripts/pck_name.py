#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Prints a Godot pack's project name (application/config/name in its project.binary).

    python3 scripts/pck_name.py game.pck
"""
import struct
import sys

KEY = b"application/config/name"


def project_name(path: str) -> str:
    data = open(path, "rb").read()
    # project.binary: <u32 key length><key><u32 value length><u32 variant type><u32 string length><utf-8>
    i = data.find(struct.pack("<I", len(KEY)) + KEY)
    if i < 0:
        raise SystemExit(f"{path}: no application/config/name (encrypted pack, or no name set)")
    p = i + 4 + len(KEY)
    _, vtype, n = struct.unpack_from("<III", data, p)
    if vtype & 0xFF != 4:  # Variant::STRING
        raise SystemExit(f"{path}: application/config/name is not a string")
    return data[p + 12:p + 12 + n].decode("utf-8")


if __name__ == "__main__":
    print(project_name(sys.argv[1]))
