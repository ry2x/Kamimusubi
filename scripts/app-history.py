#!/usr/bin/env python3
"""Apply launch events to the latest on-disk history, including legacy maps."""

import math
from pathlib import Path
import sys

from atomic_json import update_object


def record(history, launches):
    if "scores" in history and isinstance(history["scores"], dict):
        if history.get("version") != 2:
            raise ValueError("unsupported history version")
        previous = history["scores"]
    elif history.get("version") == 2 and "scores" in history:
        raise ValueError("invalid version 2 scores")
    else:
        previous = history

    scores = {}
    for key, score in previous.items():
        key = key.strip().removesuffix(".desktop")
        if key and type(score) in (int, float) and math.isfinite(score) and score > 0:
            scores[key] = scores.get(key, 0) + score

    for key in launches:
        scores = {k: v * 0.99 for k, v in scores.items()}
        scores[key] = scores.get(key, 0) + 1
        ranked = sorted(scores, key=scores.get, reverse=True)
        scores = {k: scores[k] for k in ranked[:100] if scores[k] > 0.0001}

    history.clear()
    history.update(version=2, scores=scores)


if __name__ == "__main__":
    if len(sys.argv) < 3 or not all(key.strip() for key in sys.argv[2:]):
        sys.exit("usage: app-history.py PATH NORMALIZED_ID [NORMALIZED_ID ...]")
    try:
        update_object(Path(sys.argv[1]), "app history", lambda data: record(data, sys.argv[2:]))
    except (OSError, ValueError, RuntimeError, OverflowError) as error:
        sys.exit(f"app-history: {error}")
