#!/usr/bin/env python3
"""Atomically merge a batch of section updates into the user's config."""

import json
from pathlib import Path
import sys

from atomic_json import reject_constant, update_object


def apply_patch(path, payload):
    try:
        patch = json.loads(payload, parse_constant=reject_constant)
    except ValueError as error:
        raise ValueError(f"invalid patch JSON: {error}") from error
    if not isinstance(patch, dict) or not all(
        isinstance(section, dict) for section in patch.values()
    ):
        raise ValueError("patch must be an object whose sections are objects")

    def merge(config):
        for name, updates in patch.items():
            section = config.setdefault(name, {})
            if not isinstance(section, dict):
                raise ValueError(f"config section {name!r} must be a JSON object")
            section.update(updates)

    update_object(path, "config", merge)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: config-patch.py PATH JSON_PATCH")

    path = Path(sys.argv[1])
    try:
        apply_patch(path, sys.argv[2])
    except (OSError, ValueError, RuntimeError) as error:
        sys.exit(f"config-patch: {path}: {error}")
