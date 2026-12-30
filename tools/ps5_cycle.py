#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Closes the running title, uploads an app image, launches the title, waits for a log line, closes it
again and prints the log. Talks to ProsperoMgr's HTTP API on the console (port 7070).

  python3 tools/ps5_cycle.py --host 192.168.0.181 --title PPSA99864 \
      --image build/ModuleCheck.exfat --dest /data/homebrew/ModuleCheck.exfat \
      --log /data/PPSA99864/userdata/module_check.log --until "DONE "

Without --image it only launches and waits. Without --log it launches and returns.
"""
import argparse
import json
import os
import subprocess
import sys
import time
import urllib.parse
import urllib.request


def api(host, method, path, body=None, timeout=30):
    url = "http://%s:7070%s" % (host, path)
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.status, r.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()


def running(host):
    status, raw = api(host, "GET", "/api/titles/running")
    try:
        return json.loads(raw).get("title_id", "") if status == 200 else ""
    except ValueError:
        return ""


def close(host):
    if not running(host):
        return
    status, raw = api(host, "POST", "/api/titles/close", {})
    print("close:", status, raw.decode(errors="replace").strip())
    for _ in range(20):
        if not running(host):
            return
        time.sleep(0.5)


def read_log(host, path):
    status, raw = api(host, "GET", "/api/ftp/download?path=" + urllib.parse.quote(path))
    return raw.decode(errors="replace") if status == 200 else ""


def log_stamp(host, path):
    """The log's size and modification time, from the folder listing ("" when it is not there)."""
    folder, name = os.path.split(path)
    status, raw = api(host, "GET", "/api/ftp/list?path=" + urllib.parse.quote(folder))
    try:
        for e in json.loads(raw).get("entries", []) if status == 200 else []:
            if e.get("name") == name:
                return "%s %s" % (e.get("modified"), e.get("size"))
    except ValueError:
        pass
    return ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--host", default="192.168.0.181")
    ap.add_argument("--title", required=True)
    ap.add_argument("--image")
    ap.add_argument("--dest")
    ap.add_argument("--log")
    ap.add_argument("--until", default="DONE ")
    ap.add_argument("--timeout", type=float, default=240)
    ap.add_argument("--keep-open", action="store_true", help="leave the title running at the end")
    a = ap.parse_args()

    close(a.host)
    if a.image:
        dest = a.dest or "/data/homebrew/" + os.path.basename(a.image)
        here = os.path.dirname(os.path.abspath(__file__))
        subprocess.run([sys.executable, os.path.join(here, "prospero_upload.py"), a.host, a.image, dest], check=True)
        # ShadowMount+ remounts the image it sees change; give it a moment before launching.
        time.sleep(8)

    # A run that writes the same text as the last one is still seen: the log's modification time changes.
    old = log_stamp(a.host, a.log) if a.log else ""
    # Right after an upload the image is still being remounted and the launch is refused for a while.
    for attempt in range(20):
        status, raw = api(a.host, "POST", "/api/titles/launch", {"title_id": a.title})
        print("launch:", status, raw.decode(errors="replace").strip())
        if status == 200:
            break
        time.sleep(3)
    if status != 200:
        return 1
    if not a.log:
        return 0

    start = time.time()
    text = ""
    while time.time() - start < a.timeout:
        time.sleep(3)
        if log_stamp(a.host, a.log) != old:
            text = read_log(a.host, a.log)
            if a.until in text:
                break
        if not running(a.host) and time.time() - start > 15:
            print("title is no longer running (crash?)")
            break
    else:
        print("timed out waiting for %r" % a.until)
    if not a.keep_open:
        close(a.host)
    print(text)
    return 0 if a.until in text else 2


if __name__ == "__main__":
    sys.exit(main())
