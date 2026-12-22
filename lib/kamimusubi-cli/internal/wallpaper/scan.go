// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

// Package wallpaper handles the static fallback for older Mikahayahi installations.
package wallpaper

import (
	"bytes"
	"context"
	"crypto/sha1"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"slices"
	"syscall"
	"time"
)

type row [2]string
type pending struct {
	index  int
	source os.FileInfo
	target string
}

func scan(ctx context.Context, dir, cache string) ([]row, []pending, error) {
	const readAndSearch = 4 | 1
	if info, err := os.Stat(dir); err != nil || !info.IsDir() || syscall.Access(dir, readAndSearch) != nil {
		return nil, nil, fmt.Errorf("Cannot read wallpaper directory: %s", dir)
	}
	// Preserve find -L path spelling, symlink traversal and cycle detection.
	output, err := exec.CommandContext(ctx, "find", "-L", dir, "-type", "f",
		"(", "-iname", "*.png", "-o", "-iname", "*.jpg", "-o", "-iname", "*.jpeg",
		"-o", "-iname", "*.webp", "-o", "-iname", "*.jxl", ")", "-print0").Output()
	var exit *exec.ExitError
	if ctx.Err() != nil {
		return nil, nil, ctx.Err()
	}
	// A cycle or inaccessible descendant still leaves usable results.
	if err != nil && !errors.As(err, &exit) {
		return nil, nil, err
	}
	names := bytes.Split(output, []byte{0})
	slices.SortFunc(names, bytes.Compare)
	rows := make([]row, 0, len(names))
	var missing []pending
	for _, name := range names {
		if len(name) == 0 {
			continue
		}
		if ctx.Err() != nil {
			return nil, nil, ctx.Err()
		}
		path := string(name)
		source, err := os.Stat(path)
		if err != nil {
			continue
		}
		target := filepath.Join(cache, fmt.Sprintf("%x.webp", sha1.Sum(name)))
		cached, err := os.Stat(target)
		if err != nil || !cached.Mode().IsRegular() || cached.Size() == 0 || !cached.ModTime().After(source.ModTime()) {
			missing = append(missing, pending{len(rows), source, target})
			target = ""
		}
		rows = append(rows, row{path, target})
	}
	return rows, missing, nil
}

func generate(ctx context.Context, converter, path, staging string, job pending) bool {
	for _, crop := range [][]string{{"--smartcrop", "attention"}, nil} {
		args := append([]string{path, "-s", "520x320"}, crop...)
		args = append(args, "-o", staging+"[Q=84,strip]")
		if err := exec.CommandContext(ctx, converter, args...).Run(); err != nil {
			_ = os.Remove(staging)
			continue
		}
		stamp, err := os.Stat(staging)
		if err != nil || stamp.Size() == 0 {
			continue
		}
		current, err := os.Stat(path)
		if err != nil || !os.SameFile(current, job.source) || !current.ModTime().Equal(job.source.ModTime()) || current.Size() != job.source.Size() {
			return false
		}
		if !stamp.ModTime().After(current.ModTime()) {
			if os.Chtimes(staging, stamp.ModTime(), current.ModTime().Add(time.Second)) != nil {
				return false
			}
		}
		return ctx.Err() == nil && os.Rename(staging, job.target) == nil
	}
	return false
}

func Scan(dir, cache string) error {
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGTERM, os.Interrupt, syscall.SIGPIPE)
	defer stop()
	rows, missing, err := scan(ctx, dir, cache)
	if ctx.Err() != nil {
		return nil
	}
	if err != nil {
		return err
	}
	// Show the originals immediately, then publish at most one updated list.
	enc := json.NewEncoder(os.Stdout)
	if err = enc.Encode(rows); err != nil || len(missing) == 0 {
		return err
	}
	converter, err := exec.LookPath("vipsthumbnail")
	if err != nil {
		return nil
	}
	if err = os.MkdirAll(cache, 0755); err != nil {
		return err
	}
	work, err := os.MkdirTemp(cache, ".thumb-*")
	if err != nil {
		return err
	}
	defer os.RemoveAll(work)
	staging := filepath.Join(work, "thumbnail.webp")
	changed := false
	for _, job := range missing {
		if ctx.Err() != nil {
			return nil
		}
		if generate(ctx, converter, rows[job.index][0], staging, job) {
			rows[job.index][1] = job.target
			changed = true
		} else {
			_ = os.Remove(staging)
		}
	}
	if changed && ctx.Err() == nil {
		return enc.Encode(rows)
	}
	return nil
}
