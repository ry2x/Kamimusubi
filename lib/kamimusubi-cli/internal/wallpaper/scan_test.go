// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package wallpaper

import (
	"bytes"
	"context"
	"crypto/sha1"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"
)

const stubScript = `#!/bin/sh
set -eu
printf '%s\n' "$*" >> "$FAKE_LOG"
src=$1; for a; do out=$a; done; out=${out%\[*}
case "$FAKE_MODE:$*" in
	retry_fail:*--smartcrop*) exit 1 ;;
	retry_empty:*--smartcrop*) : > "$out"; exit 0 ;;
	fail:*) exit 1 ;;
esac
printf thumb > "$out"
case "$FAKE_MODE" in
	mutate_size) printf changed-size > "$src"; touch -r "$FAKE_REF" "$src" ;;
	mutate_mtime) touch -d '2026-02-03T04:05:16Z' "$src" ;;
	mutate_inode) printf 12345678 > "$src.new"; touch -r "$FAKE_REF" "$src.new"; mv -f "$src.new" "$src" ;;
	mutate_remove) rm -f "$src" ;;
esac
`

func writeTimed(t *testing.T, path string, data []byte, mt time.Time) os.FileInfo {
	t.Helper()
	if err := os.WriteFile(path, data, 0644); err != nil {
		t.Fatal(err)
	}
	if err := os.Chtimes(path, mt, mt); err != nil {
		t.Fatal(err)
	}
	info, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	return info
}

func TestScanCacheTimestamps(t *testing.T) {
	dir, cache := t.TempDir(), t.TempDir()
	base := time.Date(2026, 2, 3, 4, 5, 6, 0, time.UTC)
	cases := []struct {
		name           string
		offset         time.Duration
		cached, wantOk bool
	}{
		{"1-fresh.png", time.Second, true, true},
		{"2-equal.jpg", 0, true, false},
		{"3-stale.webp", -time.Second, true, false},
		{"4-missing.jxl", 0, false, false},
	}
	for _, tc := range cases {
		p := filepath.Join(dir, tc.name)
		writeTimed(t, p, []byte("img"), base)
		if tc.cached {
			writeTimed(t, filepath.Join(cache, fmt.Sprintf("%x.webp", sha1.Sum([]byte(p)))), []byte("thumb"), base.Add(tc.offset))
		}
	}
	rows, missing, err := scan(context.Background(), dir, cache)
	if err != nil || len(rows) != len(cases) || len(missing) != 3 {
		t.Fatalf("scan: err=%v rows=%d missing=%d", err, len(rows), len(missing))
	}
	for i, tc := range cases {
		if (rows[i][1] != "") != tc.wantOk {
			t.Errorf("%s: cached=%q, wantOk=%v", tc.name, rows[i][1], tc.wantOk)
		}
	}
}

func TestGenerate(t *testing.T) {
	stub := filepath.Join(t.TempDir(), "fake-vipsthumbnail")
	if err := os.WriteFile(stub, []byte(stubScript), 0755); err != nil {
		t.Fatal(err)
	}
	base := time.Date(2026, 2, 3, 4, 5, 6, 0, time.UTC)
	future := time.Now().Add(time.Hour).Truncate(time.Second)

	for _, tc := range []struct {
		mode      string
		mtime     time.Time
		wantOK    bool
		wantCalls int
	}{
		{"ok", future, true, 1},
		{"retry_fail", base, true, 2},
		{"retry_empty", base, true, 2},
		{"fail", base, false, 2},
		{"mutate_size", base, false, 1},
		{"mutate_mtime", base, false, 1},
		{"mutate_inode", base, false, 1},
		{"mutate_remove", base, false, 1},
	} {
		t.Run(tc.mode, func(t *testing.T) {
			work := t.TempDir()
			src, ref, logPath := filepath.Join(work, "wall.png"), filepath.Join(work, "ref"), filepath.Join(work, "calls.log")
			srcInfo := writeTimed(t, src, []byte("12345678"), tc.mtime)
			writeTimed(t, ref, []byte("r"), tc.mtime)
			t.Setenv("FAKE_MODE", tc.mode)
			t.Setenv("FAKE_LOG", logPath)
			t.Setenv("FAKE_REF", ref)

			job := pending{source: srcInfo, target: filepath.Join(work, "out.webp")}
			if got := generate(context.Background(), stub, src, filepath.Join(work, "staging.webp"), job); got != tc.wantOK {
				t.Fatalf("generate = %v, want %v", got, tc.wantOK)
			}
			if raw, err := os.ReadFile(logPath); err != nil || bytes.Count(raw, []byte{'\n'}) != tc.wantCalls {
				t.Fatalf("calls = %d (err=%v), want %d", bytes.Count(raw, []byte{'\n'}), err, tc.wantCalls)
			}
			info, err := os.Stat(job.target)
			if tc.wantOK && (err != nil || !info.ModTime().After(tc.mtime)) {
				t.Fatalf("target err=%v info=%v (source %v)", err, info, tc.mtime)
			}
			if !tc.wantOK && err == nil {
				t.Fatalf("unexpected target %s", job.target)
			}
		})
	}
}
