// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package service

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"

	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/paths"
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/process"
)

const unit = "kamimusubi.service"

func dropIn() (string, error) {
	dir, err := paths.ConfigHome()
	if err != nil {
		return "", err
	}
	return filepath.Join(dir, "systemd/user", unit+".d/dev.conf"), nil
}

func systemctl(args ...string) *exec.Cmd {
	return exec.Command("systemctl", append([]string{"--user"}, args...)...)
}

func Restart() error { return process.Exec(systemctl("restart", unit)) }

func switchMode(mode, dir string) error {
	if err := process.Run(systemctl("daemon-reload")); err != nil {
		return err
	}
	if err := process.Run(systemctl("restart", unit)); err != nil {
		return err
	}
	fmt.Printf("Switched %s to %s mode: %s\n", unit, mode, dir)
	return nil
}

func Dev(dir string) error {
	if dir == "" {
		dir = "."
	}
	dir, err := paths.Resolve(dir)
	if err != nil {
		return err
	}
	file, err := dropIn()
	if err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Dir(file), 0755); err != nil {
		return err
	}
	// systemd expands specifiers even in quoted Environment values.
	value := strconv.Quote("KAMIMUSUBI_DIR=" + strings.ReplaceAll(dir, "%", "%%"))
	if err := paths.WriteAtomic(file, []byte("[Service]\nEnvironment="+value+"\n")); err != nil {
		return err
	}
	return switchMode("dev", dir)
}

func Prod() error {
	file, err := dropIn()
	if err != nil {
		return err
	}
	if err := os.Remove(file); err == nil {
		_ = os.Remove(filepath.Dir(file))
	} else if !errors.Is(err, os.ErrNotExist) {
		return err
	}
	return switchMode("prod", paths.Installed)
}

func configured(data string) string {
	for _, line := range strings.Split(data, "\n") {
		value, ok := strings.CutPrefix(line, "Environment=")
		if !ok {
			continue
		}
		if unquoted, err := strconv.Unquote(value); err == nil {
			value = unquoted
		}
		if dir, ok := strings.CutPrefix(value, "KAMIMUSUBI_DIR="); ok && dir != "" {
			return strings.ReplaceAll(dir, "%%", "%")
		}
	}
	return "unknown"
}

func Status() error {
	file, err := dropIn()
	if err != nil {
		return err
	}
	if data, err := os.ReadFile(file); err == nil {
		fmt.Printf("Mode:        dev (%s)\n", configured(string(data)))
	} else if errors.Is(err, os.ErrNotExist) {
		fmt.Printf("Mode:        prod (%s)\n", paths.Installed)
	} else {
		return err
	}
	fmt.Printf("Active dir:  %s\n\n", paths.Active())
	// Status is informational, including when systemd reports an inactive service.
	_ = process.Run(systemctl("status", unit, "--no-pager"))
	return nil
}
