#!/usr/bin/env python3
"""Real-time PipeWire output FFT audio spectrum emitter for Kamimusubi.

Captures live PCM audio from the active PipeWire default sink monitor via
`parec`, computes 40 logarithmic frequency bands (45 Hz .. 14 kHz) via a
Hann-windowed RFFT, applies Cava-style auto-gain + attack/gravity decay
smoothing, and emits semicolon-separated 0..100 values to stdout at ~30 FPS.
"""

import signal
import subprocess
import sys

import numpy as np

BARS = int(sys.argv[1]) if len(sys.argv) > 1 else 40
RATE = 48000
FFT_SIZE = 2048
HOP = 1600  # 30 FPS at 48 kHz
F_MIN = 45.0
F_MAX = 14000.0


def resolve_monitor_source() -> str:
    try:
        sink = subprocess.check_output(
            ["pactl", "get-default-sink"], text=True, stderr=subprocess.DEVNULL
        ).strip()
        if sink:
            return f"{sink}.monitor"
    except Exception:
        pass
    return "@DEFAULT_MONITOR@"


def build_band_edges(n_bars: int, fft_size: int, rate: int) -> list[tuple[int, int]]:
    freqs = np.fft.rfftfreq(fft_size, d=1.0 / rate)
    edges = np.geomspace(F_MIN, F_MAX, n_bars + 1)
    bands: list[tuple[int, int]] = []
    for i in range(n_bars):
        lo = int(np.searchsorted(freqs, edges[i], side="left"))
        hi = int(np.searchsorted(freqs, edges[i + 1], side="right"))
        lo = max(1, min(lo, len(freqs) - 1))
        hi = max(lo + 1, min(hi, len(freqs)))
        bands.append((lo, hi))
    return bands


def read_exact(stream, nbytes: int) -> bytes:
    chunks = []
    remaining = nbytes
    while remaining > 0:
        chunk = stream.read(remaining)
        if not chunk:
            return b""
        chunks.append(chunk)
        remaining -= len(chunk)
    return b"".join(chunks)


def main() -> int:
    source = resolve_monitor_source()
    proc = subprocess.Popen(
        [
            "parec",
            "-d",
            source,
            "--format=s16le",
            "--channels=1",
            f"--rate={RATE}",
            "--latency-msec=25",
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        bufsize=0,
    )

    def handle_term(_sig, _frame):
        try:
            proc.terminate()
        except OSError:
            pass
        sys.exit(0)

    signal.signal(signal.SIGTERM, handle_term)
    signal.signal(signal.SIGINT, handle_term)

    window = np.hanning(FFT_SIZE).astype(np.float32)
    bands = build_band_edges(BARS, FFT_SIZE, RATE)
    tilt = np.linspace(0.82, 1.85, BARS, dtype=np.float32)

    ring = np.zeros(FFT_SIZE, dtype=np.float32)
    smooth = np.zeros(BARS, dtype=np.float32)
    peak_env = 0.03
    hop_bytes = HOP * 2

    stdout = proc.stdout
    if stdout is None:
        return 1

    try:
        while True:
            raw = read_exact(stdout, hop_bytes)
            if not raw:
                break
            samples = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
            ring = np.roll(ring, -HOP)
            ring[-HOP:] = samples

            rms = float(np.sqrt(np.mean(samples * samples)))
            if rms < 1e-5:
                smooth *= 0.72
                smooth[smooth < 0.01] = 0.0
                vals = ";".join(str(int(v * 100)) for v in smooth)
                sys.stdout.write(vals + "\n")
                sys.stdout.flush()
                continue

            spec = np.abs(np.fft.rfft(ring * window)) / (FFT_SIZE * 0.5)
            raw_bars = np.empty(BARS, dtype=np.float32)
            for i, (lo, hi) in enumerate(bands):
                raw_bars[i] = float(np.sqrt(np.mean(spec[lo:hi] ** 2))) * tilt[i]

            # Log-compress magnitudes so quiet & loud passages both render expressively like Cava
            log_bars = np.log1p(raw_bars * 240.0)
            frame_peak = float(np.max(log_bars))
            if frame_peak > peak_env:
                peak_env = peak_env * 0.65 + frame_peak * 0.35
            else:
                peak_env = max(0.05, peak_env * 0.985)

            norm = np.clip(np.power(log_bars / max(peak_env, 1e-4), 0.85), 0.0, 1.0)

            rising = norm > smooth
            smooth = np.where(rising, smooth * 0.28 + norm * 0.72, smooth * 0.75 + norm * 0.25)

            padded = np.pad(smooth, 1, mode="edge")
            blended = padded[:-2] * 0.16 + padded[1:-1] * 0.68 + padded[2:] * 0.16

            vals = ";".join(str(int(min(100, max(0, round(v * 100))))) for v in blended)
            sys.stdout.write(vals + "\n")
            sys.stdout.flush()
    except (BrokenPipeError, KeyboardInterrupt):
        pass
    finally:
        try:
            proc.terminate()
            proc.wait(timeout=1)
        except Exception:
            try:
                proc.kill()
            except Exception:
                pass
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
