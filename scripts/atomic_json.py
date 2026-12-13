"""Shared JSON persistence for shell and modal processes."""

import fcntl
import json
import os
from pathlib import Path
import stat
import tempfile


def reject_constant(value):
    raise ValueError(f"invalid JSON value {value}")


def read_object(path, kind):
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
    except FileNotFoundError:
        return {}, 0o600

    with os.fdopen(fd, encoding="utf-8") as source:
        mode = os.fstat(source.fileno()).st_mode
        if not stat.S_ISREG(mode):
            raise ValueError(f"{kind} must be a regular file")
        try:
            config = json.load(source, parse_constant=reject_constant)
        except ValueError as error:
            raise ValueError(f"invalid {kind} JSON: {error}") from error
    if not isinstance(config, dict):
        raise ValueError(f"{kind} must be a JSON object")
    return config, stat.S_IMODE(mode)


def write_object(path, config, mode):
    fd, staged = tempfile.mkstemp(dir=path.parent, prefix=".json-")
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


def update_object(path, kind, update):
    """Hold one lock across the read, mutation and atomic replacement."""
    path = path.resolve()
    path.parent.mkdir(parents=True, exist_ok=True)
    # The directory stays in place when the config inode is replaced.
    directory_fd = os.open(path.parent, os.O_RDONLY | os.O_DIRECTORY)
    try:
        fcntl.flock(directory_fd, fcntl.LOCK_EX)
        data, mode = read_object(path, kind)
        update(data)
        write_object(path, data, mode)
    finally:
        os.close(directory_fd)
