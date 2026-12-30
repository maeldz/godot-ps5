#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Upload a file to a PS5 running ProsperoMgr (https://github.com/notmaj0r/ProsperoMgr), in resumable chunks.

    python3 tools/prospero_upload.py <console-ip> <local file> <console path>
    python3 tools/prospero_upload.py 192.168.0.10 out/MyGame.exfat /data/homebrew/MyGame.exfat

Creates the destination folder, sends 32 MiB chunks to /api/ftp/upload/chunk and overwrites an existing
file. Standard library only.
"""
import json
import os
import sys
import time
import urllib.parse
import urllib.request

CHUNK = 32 * 1024 * 1024


def post(url, body, ctype):
    req = urllib.request.Request(url, data=body, method='POST', headers={'Content-Type': ctype})
    with urllib.request.urlopen(req, timeout=300) as r:
        return json.loads(r.read() or b'{}')


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    host, local, remote = sys.argv[1:]
    base = f'http://{host}:7070'
    total = os.path.getsize(local)
    post(base + '/api/ftp/mkdirs', json.dumps({'paths': [os.path.dirname(remote)]}).encode(), 'application/json')
    upload_id = f'u{int(time.time())}{os.getpid()}'
    start = time.time()
    offset = 0
    with open(local, 'rb') as f:
        while offset < total:
            chunk = f.read(CHUNK)
            q = urllib.parse.urlencode({'path': remote, 'upload_id': upload_id, 'offset': offset,
                                        'total': total, 'overwrite': 1})
            res = post(f'{base}/api/ftp/upload/chunk?{q}', chunk, 'application/octet-stream')
            if not res.get('ok'):
                sys.exit(f'upload failed: {res}')
            offset = int(res['next_offset'])
            mb = offset / 1048576
            print(f'\r{mb:.0f}/{total / 1048576:.0f} MB  {mb / max(time.time() - start, 0.001):.1f} MB/s',
                  end='', flush=True)
    print('\ndone', remote)


if __name__ == '__main__':
    main()
