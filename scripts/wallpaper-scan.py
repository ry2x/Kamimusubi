#!/usr/bin/env python3
"""Publish the wallpaper list, then warm missing thumbnails without rescanning."""

import hashlib
import json
import os
import shutil
import signal
import stat
import subprocess
import sys
import tempfile


def scan(directory, cache):
    if not os.path.isdir(directory) or not os.access(directory, os.R_OK | os.X_OK):
        raise OSError(f"Cannot read wallpaper directory: {directory}")

    # Keep find -L's path spelling, symlink traversal and cycle detection.
    image_filter = [
        "(", "-iname", "*.png", "-o", "-iname", "*.jpg", "-o", "-iname", "*.jpeg",
        "-o", "-iname", "*.webp", "-o", "-iname", "*.jxl", ")",
    ]
    files = subprocess.run(
        ["find", "-L", directory, "-type", "f", *image_filter, "-print0"],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
    )
    rows = []
    missing = []
    names = files.stdout.split(b"\0")[:-1]
    for name in sorted(names):
        path = os.fsdecode(name)
        key = hashlib.sha1(name).hexdigest()
        target = os.path.join(cache, key + ".webp")
        try:
            source = os.stat(path)
        except OSError:
            continue
        try:
            cached = os.stat(target)
            fresh = (stat.S_ISREG(cached.st_mode) and cached.st_size > 0
                     and cached.st_mtime_ns > source.st_mtime_ns)
        except OSError:
            fresh = False
        if not fresh:
            missing.append((len(rows), path, target, source))
        # QML strings must be valid Unicode even if a Linux filename isn't UTF-8.
        rows.append([name.decode("utf-8", errors="replace"), target if fresh else ""])
    return rows, missing


def generate(converter, path, target, source, staging):
    for crop in (["--smartcrop", "attention"], []):
        result = subprocess.run(
            [converter, path, "-s", "520x320", *crop, "-o", staging + "[Q=84,strip]"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        if result.returncode == 0 and os.path.getsize(staging) > 0:
            break
    else:
        return False

    current = os.stat(path)
    if (not os.path.samestat(current, source) or current.st_mtime_ns != source.st_mtime_ns
            or current.st_size != source.st_size):
        return False
    stamp = os.stat(staging)
    if stamp.st_mtime_ns <= source.st_mtime_ns:
        os.utime(staging, ns=(stamp.st_atime_ns, source.st_mtime_ns + 1_000_000_000))
    os.replace(staging, target)
    return True


def publish(rows):
    print(json.dumps(rows, separators=(",", ":")), flush=True)


def main(directory, cache):
    rows, missing = scan(directory, cache)
    publish(rows)
    converter = shutil.which("vipsthumbnail")
    if not missing or not converter:
        return

    os.makedirs(cache, exist_ok=True)
    changed = False
    # Only complete WebPs enter the shared cache, even if two selectors overlap.
    with tempfile.TemporaryDirectory(dir=cache) as work:
        staging = os.path.join(work, "thumbnail.webp")
        for index, path, target, source in missing:
            try:
                if generate(converter, path, target, source, staging):
                    rows[index][1] = target
                    changed = True
            except OSError:
                continue
    if changed:
        publish(rows)


if __name__ == "__main__":
    # Run temporary-file and subprocess cleanup when the selector replaces this job.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    try:
        main(*sys.argv[1:])
    except OSError as error:
        sys.exit(str(error))
