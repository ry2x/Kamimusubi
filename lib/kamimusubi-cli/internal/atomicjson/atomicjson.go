// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

// Package atomicjson serializes updates from the shell and its isolated modals.
package atomicjson

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"unicode/utf16"
	"unicode/utf8"
)

// Valid also rejects unpaired UTF-16 escapes. encoding/json silently replaces
// them with U+FFFD, which can merge distinct keys when an object is rewritten.
func Valid(data []byte) bool {
	if !utf8.Valid(data) || !json.Valid(data) {
		return false
	}
	// json.Valid guarantees complete escape sequences, including four hex
	// digits after each \u. Skip escaped backslashes as a single unit.
	for i := 0; i < len(data); i++ {
		if data[i] != '\\' {
			continue
		}
		i++
		if data[i] != 'u' {
			continue
		}
		first, _ := strconv.ParseUint(string(data[i+1:i+5]), 16, 16)
		i += 4
		if !utf16.IsSurrogate(rune(first)) {
			continue
		}
		if i+6 >= len(data) || data[i+1] != '\\' || data[i+2] != 'u' {
			return false
		}
		second, _ := strconv.ParseUint(string(data[i+3:i+7]), 16, 16)
		if utf16.DecodeRune(rune(first), rune(second)) == utf8.RuneError {
			return false
		}
		i += 6
	}
	return true
}

// Resolve symlinks even when the target or some parent directories are missing.
// Process ".." after symlink expansion, before creating any directories.
func resolve(name string) (string, error) {
	if name == "" {
		return "", fmt.Errorf("empty path")
	}
	dir := "/"
	if !filepath.IsAbs(name) {
		cwd, err := os.Getwd()
		if err != nil {
			return "", err
		}
		dir = cwd
	}
	links := 0
	for name != "" {
		var part string
		part, name, _ = strings.Cut(name, "/")
		if part == "" || part == "." {
			continue
		}
		next := filepath.Join(dir, part)
		info, err := os.Lstat(next)
		if os.IsNotExist(err) || (err == nil && info.Mode()&os.ModeSymlink == 0) {
			dir = next
			continue
		}
		if err != nil {
			return "", err
		}
		links++
		if links > 40 {
			return "", fmt.Errorf("too many symbolic links at %s", next)
		}
		target, err := os.Readlink(next)
		if err != nil {
			return "", err
		}
		if filepath.IsAbs(target) {
			dir = "/"
		}
		name = target + "/" + name
	}
	return dir, nil
}

func read(name, kind string) ([]byte, os.FileMode, error) {
	f, err := os.OpenFile(name, os.O_RDONLY|syscall.O_NONBLOCK|syscall.O_NOFOLLOW, 0)
	if os.IsNotExist(err) {
		return []byte("{}"), 0600, nil
	}
	if err != nil {
		return nil, 0, err
	}
	defer f.Close()
	info, err := f.Stat()
	if err != nil {
		return nil, 0, err
	}
	if !info.Mode().IsRegular() {
		return nil, 0, fmt.Errorf("%s must be a regular file", kind)
	}
	data, err := io.ReadAll(f)
	if err != nil {
		return nil, 0, err
	}
	if !Valid(data) {
		return nil, 0, fmt.Errorf("invalid %s JSON", kind)
	}
	data = bytes.TrimSpace(data)
	if data[0] != '{' {
		return nil, 0, fmt.Errorf("%s must be a JSON object", kind)
	}
	return data, info.Mode(), nil
}

func Update(path, kind string, update func(Object) (any, error)) error {
	name, err := resolve(path)
	if err != nil {
		return err
	}
	dir := filepath.Dir(name)
	if err = os.MkdirAll(dir, 0755); err != nil {
		return err
	}
	// Lock the directory because rename replaces the file inode.
	lock, err := os.OpenFile(dir, os.O_RDONLY|syscall.O_DIRECTORY, 0)
	if err != nil {
		return err
	}
	defer lock.Close()
	if err = syscall.Flock(int(lock.Fd()), syscall.LOCK_EX); err != nil {
		return err
	}
	data, mode, err := read(name, kind)
	if err != nil {
		return err
	}
	var object Object
	if err = json.Unmarshal(data, &object); err != nil {
		return err
	}
	value, err := update(object)
	if err != nil {
		return err
	}

	tmp, err := os.CreateTemp(dir, ".json-*")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	enc := json.NewEncoder(tmp)
	enc.SetIndent("", "    ")
	enc.SetEscapeHTML(false)
	if err = enc.Encode(value); err == nil {
		err = tmp.Chmod(mode)
	}
	if err == nil {
		err = tmp.Sync()
	}
	closeErr := tmp.Close()
	if err != nil {
		return err
	}
	if closeErr != nil {
		return closeErr
	}
	return os.Rename(tmp.Name(), name)
}
