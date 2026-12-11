#!/usr/bin/env python3
"""Stream live microphone input level (0..100) from PipeWire/PulseAudio via parec."""

import math
import signal
import struct
import subprocess
import sys

SAMPLE_RATE = 16000
FRAME_SAMPLES = 640  # ~40ms per update (25 fps)
FRAME_BYTES = FRAME_SAMPLES * 2  # s16le mono
MIN_DB = -56.0
MAX_DB = -4.0


def main() -> None:
    device = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1] else "@DEFAULT_SOURCE@"
    cmd = [
        "parec",
        "--format=s16le",
        "--channels=1",
        f"--rate={SAMPLE_RATE}",
        "--latency-msec=40",
        f"--device={device}",
    ]
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)

    def _stop(*_args) -> None:
        try:
            proc.terminate()
        except OSError:
            pass
        sys.exit(0)

    signal.signal(signal.SIGTERM, _stop)
    signal.signal(signal.SIGINT, _stop)
    signal.signal(signal.SIGPIPE, _stop)

    smoothed = 0.0
    buf = bytearray()
    stdout = proc.stdout
    try:
        while stdout is not None:
            chunk = stdout.read(FRAME_BYTES - len(buf))
            if not chunk:
                break
            buf.extend(chunk)
            if len(buf) < FRAME_BYTES:
                continue

            samples = struct.unpack(f"<{FRAME_SAMPLES}h", buf[:FRAME_BYTES])
            del buf[:FRAME_BYTES]

            sq_sum = 0.0
            for s in samples:
                sq_sum += s * s
            rms = math.sqrt(sq_sum / FRAME_SAMPLES) / 32768.0

            if rms <= 1e-6:
                target = 0.0
            else:
                db = 20.0 * math.log10(rms)
                target = max(0.0, min(1.0, (db - MIN_DB) / (MAX_DB - MIN_DB)))

            # Fast attack, smooth decay for natural VU feel
            if target >= smoothed:
                smoothed = smoothed * 0.25 + target * 0.75
            else:
                smoothed = smoothed * 0.72 + target * 0.28
            if smoothed < 0.005:
                smoothed = 0.0

            print(int(round(smoothed * 100)), flush=True)
    except BrokenPipeError:
        pass
    finally:
        try:
            proc.terminate()
            proc.wait(timeout=1.0)
        except Exception:
            try:
                proc.kill()
            except Exception:
                pass


if __name__ == "__main__":
    main()
