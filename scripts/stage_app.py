#!/usr/bin/env python3
"""Stage the PS5 app around the linked engine (after tmp_lap's stage_native_link.py).

Copies the platform and runtime sources of PS5-DevBridge's simple-calc template next to the Godot
entry, drops the template's openlog() stub (the engine brings its own), links the PS5 OpenGL archive
and the AudioOut stub, and writes the title id, content id and name into sce_sys/param.json.
"""
import argparse
import json
import re
import shutil
from pathlib import Path

ap = argparse.ArgumentParser()
ap.add_argument('--work', required=True)
ap.add_argument('--app', required=True)
ap.add_argument('--title-id', required=True)
ap.add_argument('--content-tail', required=True)
ap.add_argument('--title-name', required=True)
a = ap.parse_args()
work, app = Path(a.work), Path(a.app)
template = work / 'devbridge/templates/simple-calc'

src = app / 'src/godot-smoke'
(src / 'platform/ps5').mkdir(parents=True, exist_ok=True)
(src / 'runtime').mkdir(parents=True, exist_ok=True)
for f in ['display_egl.cpp', 'system.cpp']:
    shutil.copy(template / 'src/platform/ps5' / f, src / 'platform/ps5' / f)
for f in ['app_heap.c', 'native_mmap.c', 'runtime_shims.c']:
    shutil.copy(template / 'src/runtime' / f, src / 'runtime' / f)
shutil.copy(work / 'godot-ps5/engine/platform/ps5/graphics_hooks_ps5.h', src / 'graphics_hooks_ps5.h')

shim = src / 'runtime/runtime_shims.c'
code, n = re.subn(r'\nvoid openlog\(const char \*identifier, int option, int facility\)\s*\{\s*\(void\)identifier;'
                  r'\s*\(void\)option;\s*\(void\)facility;\s*\}\s*', '\n', shim.read_text())
assert n == 1, n
shim.write_text(code)

tid, tail = a.title_id, a.content_tail
data = json.loads((app / 'sce_sys/param.json').read_text())
data.update(titleId=tid, conceptId=tid[4:], contentId=f'UP9000-{tid}_00-{tail}', contentVersion='01.000.000')
data['localizedParameters']['en-US']['titleName'] = a.title_name
(app / 'sce_sys/param.json').write_text(json.dumps(data, indent=2) + '\n')

base = (template / 'GNUmakefile').read_text().splitlines()
make = (app / 'GNUmakefile').read_text()
flags = [l for l in base if l.startswith(('APP_DEFINITIONS :=', 'APP_INCLUDE_PATHS :=', 'APP_IMPORT_STUBS :=',
                                          'APP_WRAP_SYMBOLS :='))]
assert len(flags) == 4
flags = [l + ' .deps/native/ps5-payload-sdk/target/lib/libSceAudioOut.so' if l.startswith('APP_IMPORT_STUBS :=')
         # engine threads get a bigger stack than the console's default (port/engine/platform/ps5/threads_ps5.cpp)
         else l + ' pthread_create' if l.startswith('APP_WRAP_SYMBOLS :=')
         else l for l in flags]
make = make.replace('APP_STATIC_ARCHIVES := ', 'APP_STATIC_ARCHIVES := .deps/ps5-opengl/libps5opengl-group.a ', 1)
(app / 'GNUmakefile').write_text('\n'.join(flags) + '\n' + make)
print('staged', tid, a.title_name)
