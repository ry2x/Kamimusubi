#!/usr/bin/env python3
"""Atomically merge a batch of section updates into the user's config."""

import fcntl
import json
import os
from pathlib import Path
import stat
import sys
import tempfile


def reject_constant(value):
    raise ValueError(f"invalid JSON value {value}")


def read_config(path):
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
    except FileNotFoundError:
        return {}, 0o600

    with os.fdopen(fd, encoding="utf-8") as source:
        mode = os.fstat(source.fileno()).st_mode
        if not stat.S_ISREG(mode):
            raise ValueError("config must be a regular file")
        try:
            config = json.load(source, parse_constant=reject_constant)
        except ValueError as error:
            raise ValueError(f"invalid config JSON: {error}") from error
    if not isinstance(config, dict):
        raise ValueError("config must be a JSON object")
    return config, stat.S_IMODE(mode)


def write_config(path, config, mode):
    fd, staged = tempfile.mkstemp(dir=path.parent, prefix=".config-")
    try:
        with os.fdopen(fd, mode="w", encoding="utf-8") as target:
            json.dump(config, target, ensure_ascii=False, indent=4, allow_nan=False)
            target.write("\n")
            target.flush()
            os.fchmod(target.fileno(), mode)
            os.fsync(target.fileno())
        os.replace(staged, path)
    finally:
        Path(staged).unlink(missing_ok=True)


def apply_patch(path, payload):
    try:
        patch = json.loads(payload, parse_constant=reject_constant)
    except ValueError as error:
        raise ValueError(f"invalid patch JSON: {error}") from error
    if not isinstance(patch, dict) or not all(
        isinstance(section, dict) for section in patch.values()
    ):
        raise ValueError("patch must be an object whose sections are objects")

    path = path.resolve()
    path.parent.mkdir(parents=True, exist_ok=True)
    # The directory stays in place when the config inode is replaced.
    directory_fd = os.open(path.parent, os.O_RDONLY | os.O_DIRECTORY)
    try:
        fcntl.flock(directory_fd, fcntl.LOCK_EX)
        config, mode = read_config(path)
        for name, updates in patch.items():
            section = config.setdefault(name, {})
            if not isinstance(section, dict):
                raise ValueError(f"config section {name!r} must be a JSON object")
            section.update(updates)
        write_config(path, config, mode)
    finally:
        os.close(directory_fd)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: config-patch.py PATH JSON_PATCH")

    path = Path(sys.argv[1])
    try:
        apply_patch(path, sys.argv[2])
    except (OSError, ValueError, RuntimeError) as error:
        sys.exit(f"config-patch: {path}: {error}")
