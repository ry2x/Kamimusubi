// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package paths

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"syscall"
)

const Installed = "/usr/share/kamimusubi"

func Env(name, fallback string) string {
	if value := os.Getenv(name); value != "" {
		return value
	}
	return fallback
}

func ConfigHome() (string, error) {
	dir := os.Getenv("XDG_CONFIG_HOME")
	if dir == "" {
		home, err := os.UserHomeDir()
		if err != nil {
			return "", err
		}
		dir = filepath.Join(home, ".config")
	}
	if !filepath.IsAbs(dir) {
		return "", fmt.Errorf("configuration directory must be absolute: %q", dir)
	}
	return dir, nil
}

func Runtime(name string) string {
	return filepath.Join(Env("XDG_RUNTIME_DIR", "/tmp"), "kamimusubi", name)
}

func EnsureRuntime() error {
	dir := Runtime("")
	if err := os.MkdirAll(dir, 0700); err != nil {
		return err
	}
	return CheckRuntime()
}

func CheckRuntime() error {
	dir := Runtime("")
	// In particular, don't trust a pre-existing symlink or shared directory in /tmp.
	info, err := os.Lstat(dir)
	if err != nil {
		return err
	}
	uid := uint32(os.Getuid())
	if !info.IsDir() || info.Sys().(*syscall.Stat_t).Uid != uid {
		return fmt.Errorf("unsafe runtime directory %s", dir)
	}
	if info.Mode().Perm()&0022 == 0 {
		return nil
	}

	// The Bash launcher used mkdir -p, so a 0002 umask left mode 0775.
	// Only migrate inside a private XDG directory, never in shared /tmp.
	parent := filepath.Dir(dir)
	base, err := os.Lstat(parent)
	if os.Getenv("XDG_RUNTIME_DIR") == "" || !filepath.IsAbs(parent) || err != nil ||
		!base.IsDir() || base.Sys().(*syscall.Stat_t).Uid != uid || base.Mode().Perm() != 0700 {
		return fmt.Errorf("unsafe runtime directory %s", dir)
	}
	f, err := os.OpenFile(dir, os.O_RDONLY|syscall.O_DIRECTORY|syscall.O_NOFOLLOW, 0)
	if err != nil {
		return err
	}
	defer f.Close()
	current, err := f.Stat()
	if err != nil {
		return err
	}
	if !os.SameFile(info, current) {
		return fmt.Errorf("runtime directory changed: %s", dir)
	}
	return f.Chmod(0700)
}

func File(name string) bool {
	info, err := os.Stat(name)
	return err == nil && info.Mode().IsRegular()
}

func Resolve(dir string) (string, error) {
	if !filepath.IsAbs(dir) {
		cwd, err := os.Getwd()
		if err != nil {
			return "", err
		}
		// Join/Abs would collapse ".." before resolving symlinks in PWD.
		dir = cwd + string(os.PathSeparator) + dir
	}
	resolved, err := filepath.EvalSymlinks(dir)
	if err != nil {
		return "", err
	}
	if !File(filepath.Join(resolved, "shell.qml")) {
		return "", fmt.Errorf("shell.qml not found in %s", resolved)
	}
	if strings.ContainsAny(resolved, "\r\n") {
		return "", fmt.Errorf("invalid shell directory %q", resolved)
	}
	return resolved, nil
}

// Active may differ from the service drop-in until the next restart.
func Active() string {
	if CheckRuntime() == nil {
		data, _ := os.ReadFile(Runtime("shell-dir"))
		dir, _, _ := strings.Cut(string(data), "\n")
		if dir != "" && File(filepath.Join(dir, "shell.qml")) {
			return dir
		}
	}
	if dir := os.Getenv("KAMIMUSUBI_DIR"); dir != "" && File(filepath.Join(dir, "shell.qml")) {
		return dir
	}
	return Installed
}

func WriteAtomic(name string, data []byte) error {
	tmp, err := os.CreateTemp(filepath.Dir(name), "."+filepath.Base(name)+".*")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	_, err = tmp.Write(data)
	closeErr := tmp.Close()
	if err != nil {
		return err
	}
	if closeErr != nil {
		return closeErr
	}
	return os.Rename(tmp.Name(), name)
}
