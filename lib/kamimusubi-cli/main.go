// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package main

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"syscall"

	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/cmd"
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/process"
)

func main() {
	if err := cmd.Execute(os.Args); err != nil {
		var exit *exec.ExitError
		var code process.Status
		switch {
		case errors.As(err, &exit):
			if s := exit.Sys().(syscall.WaitStatus); s.Signaled() {
				os.Exit(128 + int(s.Signal()))
			}
			os.Exit(exit.ExitCode())
		case errors.As(err, &code):
			os.Exit(int(code))
		default:
			fmt.Fprintln(os.Stderr, "kamimusubi:", err)
			if errors.Is(err, exec.ErrNotFound) {
				os.Exit(127)
			}
			os.Exit(1)
		}
	}
}
