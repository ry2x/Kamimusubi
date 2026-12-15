// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

// Package process manages external commands and their exit codes.
package process

import (
	"fmt"
	"os"
	"os/exec"
	"syscall"
)

type Status int

func (s Status) Error() string { return fmt.Sprintf("exit status %d", s) }

func Available(name string) bool {
	_, err := exec.LookPath(name)
	return err == nil
}

func Run(c *exec.Cmd) error {
	c.Stdin, c.Stdout, c.Stderr = os.Stdin, os.Stdout, os.Stderr
	return c.Run()
}

func Exec(c *exec.Cmd) error {
	if c.Err != nil {
		return c.Err
	}
	return syscall.Exec(c.Path, c.Args, c.Environ())
}
