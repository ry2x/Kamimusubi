// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package shell

import (
	"os"
	"os/exec"

	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/paths"
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/process"
)

// Tests link a separate binary with the Quickshell path replaced by a stub.
var QS = "/usr/bin/qs"

func Command(dir string, lock bool) (*exec.Cmd, error) {
	cli, err := os.Executable()
	if err != nil {
		return nil, err
	}
	file := dir
	backend := paths.Env("QSG_RHI_BACKEND", "vulkan")
	malloc := "narenas:2,dirty_decay_ms:1000,muzzy_decay_ms:1000"
	if lock {
		file = dir + "/modal-lock.qml"
		// SkwdVideoItem imports the renderer's GPU frames through OpenGL/EGL.
		backend = "opengl"
		malloc = "narenas:2,dirty_decay_ms:500,muzzy_decay_ms:500"
	}
	c := exec.Command(QS, "-p", file)
	c.Env = append(os.Environ(), "KAMIMUSUBI_CLI="+cli, "KAMIMUSUBI_DIR="+dir,
		"QSG_RHI_BACKEND="+backend,
		"QSG_RENDER_LOOP="+paths.Env("QSG_RENDER_LOOP", "basic"),
		"MALLOC_CONF="+paths.Env("MALLOC_CONF", malloc))
	return c, nil
}

func Run(dir string) error {
	if dir == "" {
		dir = paths.Env("KAMIMUSUBI_DIR", paths.Installed)
	}
	dir, err := paths.Resolve(dir)
	if err != nil {
		return err
	}
	if err := paths.EnsureRuntime(); err != nil {
		return err
	}
	c, err := Command(dir, false)
	if err != nil {
		return err
	}
	if err := paths.WriteAtomic(paths.Runtime("shell-dir"), []byte(dir+"\n")); err != nil {
		return err
	}
	return process.Exec(c)
}

func IPC(args ...string) error {
	call := append([]string{"ipc", "-p", paths.Active(), "call"}, args...)
	return process.Exec(exec.Command(QS, call...))
}
