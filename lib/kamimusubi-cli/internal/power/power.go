// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

// Package power implements the resident shell's power menu protocol.
package power

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"syscall"

	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/paths"
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/process"
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/shell"
)

var reply = regexp.MustCompile(`^s "([a-z-]+)"$`)

func capability(method string) string {
	if !process.Available("systemctl") {
		return "missing"
	}
	data, err := exec.Command("busctl", "--system", "--timeout=2s", "call", "org.freedesktop.login1",
		"/org/freedesktop/login1", "org.freedesktop.login1.Manager", method).Output()
	match := reply.FindStringSubmatch(strings.TrimRight(string(data), "\n"))
	if err != nil || match == nil {
		return "unknown"
	}
	return match[1]
}

func Check(dir string) {
	locker, logout := "no-locker", "no-session"
	modal := filepath.Join(dir, "modal-lock.qml")
	native := process.Available(shell.QS) && paths.File(modal) && syscall.Access(modal, 4) == nil
	if os.Getenv("WAYLAND_DISPLAY") != "" && (native || process.Available("hyprlock")) {
		locker = "yes"
	}
	if os.Getenv("HYPRLAND_INSTANCE_SIGNATURE") != "" && process.Available("hyprctl") {
		logout = "yes"
	}
	fmt.Println("lock", locker)
	fmt.Println("logout", logout)
	fmt.Println("suspend", capability("CanSuspend"))
	fmt.Println("reboot", capability("CanReboot"))
	fmt.Println("shutdown", capability("CanPowerOff"))
}

func Action(name string) error {
	switch name {
	case "logout":
		data, err := exec.Command("hyprctl", "eval", "hl.dispatch(hl.dsp.exit())").Output()
		if err != nil {
			return err
		}
		// hyprctl can report Lua errors with exit code zero.
		if strings.TrimRight(string(data), "\n") != "ok" {
			return errors.New("Hyprland logout failed")
		}
		return nil
	case "suspend", "reboot":
		return process.Exec(exec.Command("systemctl", name))
	case "shutdown":
		return process.Exec(exec.Command("systemctl", "poweroff"))
	default:
		return process.Status(2)
	}
}
