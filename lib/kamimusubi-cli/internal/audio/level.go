// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package audio

import (
	"context"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"math"
	"os"
	"os/exec"
	"os/signal"
	"syscall"
)

const frameSamples = 640 // 40 ms at 16 kHz

func smooth(frame []byte, previous float64) float64 {
	var sum float64
	for len(frame) >= 2 {
		sample := float64(int16(binary.LittleEndian.Uint16(frame)))
		sum += sample * sample
		frame = frame[2:]
	}
	rms := math.Sqrt(sum/frameSamples) / 32768
	target := 0.0
	if rms > 1e-6 {
		db := 20 * math.Log10(rms)
		target = max(0, min(1, (db+56)/52))
	}
	// Fast attack and gradual decay.
	level := previous*0.72 + target*0.28
	if target >= previous {
		level = previous*0.25 + target*0.75
	}
	if level < 0.005 {
		return 0
	}
	return level
}

func stream(in io.Reader, out io.Writer) error {
	var frame [frameSamples * 2]byte
	var level float64
	for {
		_, err := io.ReadFull(in, frame[:])
		if err == io.EOF || err == io.ErrUnexpectedEOF {
			return nil
		}
		if err != nil {
			return err
		}
		level = smooth(frame[:], level)
		if _, err = fmt.Fprintln(out, math.RoundToEven(level*100)); err != nil {
			return err
		}
	}
}

func Level(device string) error {
	if device == "" {
		device = "@DEFAULT_SOURCE@"
	}
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGTERM, os.Interrupt, syscall.SIGPIPE)
	defer stop()
	cmd := exec.CommandContext(ctx, "parec", "--format=s16le", "--channels=1", "--rate=16000", "--latency-msec=40", "--device="+device)
	pcm, err := cmd.StdoutPipe()
	if err != nil {
		return err
	}
	if err = cmd.Start(); err != nil {
		return err
	}
	err = stream(pcm, os.Stdout)
	// An output pipe failure can end the stream while parec is still recording.
	if err != nil {
		_ = cmd.Process.Kill()
	}
	waitErr := cmd.Wait()
	if ctx.Err() != nil || errors.Is(err, syscall.EPIPE) {
		return nil
	}
	if err != nil {
		return err
	}
	return waitErr
}
