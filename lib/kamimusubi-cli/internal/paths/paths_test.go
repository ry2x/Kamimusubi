// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package paths

import (
	"os"
	"path/filepath"
	"testing"
)

func TestActive(t *testing.T) {
	t.Setenv("XDG_RUNTIME_DIR", t.TempDir())
	env, running := t.TempDir(), t.TempDir()
	t.Setenv("KAMIMUSUBI_DIR", env)
	if got := Active(); got != Installed {
		t.Fatal(got)
	}
	for _, dir := range []string{env, running} {
		if err := os.WriteFile(filepath.Join(dir, "shell.qml"), nil, 0600); err != nil {
			t.Fatal(err)
		}
	}
	if err := EnsureRuntime(); err != nil {
		t.Fatal(err)
	}
	if err := WriteAtomic(Runtime("shell-dir"), []byte(running+"\n")); err != nil {
		t.Fatal(err)
	}
	if got := Active(); got != running {
		t.Fatal(got)
	}
	if err := os.Remove(filepath.Join(running, "shell.qml")); err != nil {
		t.Fatal(err)
	}
	if got := Active(); got != env {
		t.Fatal(got)
	}
}

func TestRejectSymlinkRuntime(t *testing.T) {
	t.Setenv("XDG_RUNTIME_DIR", t.TempDir())
	if err := os.Symlink(t.TempDir(), Runtime("")); err != nil {
		t.Fatal(err)
	}
	if EnsureRuntime() == nil {
		t.Fatal("accepted linked runtime")
	}
}
