#!/usr/bin/env python3
"""Record recently copied emojis atomically in MRU order."""

from pathlib import Path
import sys

from atomic_json import update_object

MAX_RECENT = 20


def record(state, emojis):
    if "recent" in state:
        if state.get("version") not in (None, 1) or not isinstance(state["recent"], list):
            raise ValueError("invalid emoji recent format")
        previous = [item for item in state["recent"] if isinstance(item, str) and item.strip()]
    elif state:
        raise ValueError("unexpected emoji recent schema")
    else:
        previous = []

    merged = []
    seen = set()
    for item in reversed(emojis):
        token = item.strip()
        if token and token not in seen:
            seen.add(token)
            merged.append(token)
    for item in previous:
        token = item.strip()
        if token and token not in seen:
            seen.add(token)
            merged.append(token)
            if len(merged) >= MAX_RECENT:
                break

    state.clear()
    state.update(version=1, recent=merged[:MAX_RECENT])


if __name__ == "__main__":
    if len(sys.argv) < 3 or not all(arg.strip() for arg in sys.argv[2:]):
        sys.exit("usage: emoji-recent.py PATH EMOJI [EMOJI ...]")
    try:
        update_object(Path(sys.argv[1]), "emoji recent", lambda data: record(data, sys.argv[2:]))
    except (OSError, ValueError, RuntimeError) as error:
        sys.exit(f"emoji-recent: {error}")
