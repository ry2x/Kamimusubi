// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package audio

import (
	"bytes"
	"encoding/binary"
	"errors"
	"io"
	"math"
	"testing"
	"testing/iotest"
)

func pcmFrame(sample int16) []byte {
	buf := make([]byte, frameSamples*2)
	for i := 0; i < len(buf); i += 2 {
		binary.LittleEndian.PutUint16(buf[i:i+2], uint16(sample))
	}
	return buf
}

func TestSmooth(t *testing.T) {
	midTarget := (20*math.Log10(2048.0/32768.0) + 56) / 52
	for _, tc := range []struct {
		sample         int16
		previous, want float64
	}{
		{0, 0, 0},
		{1, 0, 0},
		{0, 0.006, 0},
		{0, 0.01, 0.0072},
		{-32768, 0, 0.75},
		{-32768, 0.75, 0.9375},
		{0, 1.0, 0.72},
		{2048, 0, 0.75 * midTarget},
		{2048, 1.0, 0.72 + 0.28*midTarget},
	} {
		if got := smooth(pcmFrame(tc.sample), tc.previous); math.Abs(got-tc.want) > 1e-12 {
			t.Errorf("smooth(%d, %v) = %.9f, want %.9f", tc.sample, tc.previous, got, tc.want)
		}
	}
}

func TestStreamShortReadsAndErrors(t *testing.T) {
	var pcm bytes.Buffer
	for _, s := range []int16{-32768, -32768, 0, 0} {
		pcm.Write(pcmFrame(s))
	}
	pcm.Write(pcmFrame(32767)[:173]) // trailing partial frame ignored

	var out bytes.Buffer
	if err := stream(iotest.OneByteReader(bytes.NewReader(pcm.Bytes())), &out); err != nil {
		t.Fatalf("stream: %v", err)
	}
	if want := "75\n94\n68\n49\n"; out.String() != want {
		t.Fatalf("output %q, want %q", out.String(), want)
	}

	readErr := errors.New("pcm failure")
	out.Reset()
	if err := stream(io.MultiReader(bytes.NewReader(pcmFrame(-32768)), iotest.ErrReader(readErr)), &out); !errors.Is(err, readErr) {
		t.Fatalf("got err %v, want %v", err, readErr)
	}
}
