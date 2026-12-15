// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

// Package lock coordinates CLI and QML requests through one independent runner.
package lock

import (
	"context"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"

	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/paths"
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/process"
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/shell"
)

const (
	busy process.Status = 2
	// Distinguish a runner failure from systemd-run failing to create its scope.
	failed process.Status = 3
	// An external hyprlock has no runner or state file for Request to observe.
	external process.Status = 4
)

func acquire() (*os.File, error) {
	f, err := os.OpenFile(paths.Runtime("lock.flock"), os.O_CREATE|os.O_RDWR|syscall.O_NOFOLLOW, 0600)
	if err != nil {
		return nil, err
	}
	if err := syscall.Flock(int(f.Fd()), syscall.LOCK_EX|syscall.LOCK_NB); err != nil {
		f.Close()
		return nil, err
	}
	return f, nil
}

func held() (bool, error) {
	f, err := acquire()
	if errors.Is(err, syscall.EWOULDBLOCK) {
		return true, nil
	}
	if err != nil {
		return false, err
	}
	return false, f.Close()
}

func confirmed(pid string) bool {
	data, err := os.ReadFile(paths.Runtime("lock.ready"))
	return err == nil && strings.TrimSpace(string(data)) == pid
}

func Status() string {
	if paths.CheckRuntime() != nil {
		return "unlocked"
	}
	data, err := os.ReadFile(paths.Runtime("lock.state"))
	fields := strings.Fields(string(data))
	if err != nil || len(fields) == 0 {
		return "unlocked"
	}
	pid, err := strconv.Atoi(fields[0])
	if err != nil || pid <= 0 || syscall.Kill(pid, 0) != nil {
		return "unlocked"
	}
	if ok, _ := held(); !ok {
		return "unlocked"
	}
	if len(fields) == 2 && fields[1] == "fallback" {
		return "fallback"
	}
	if confirmed(fields[0]) {
		return "locked"
	}
	return "starting"
}

// Run keeps the same flock across the primary and fallback. Only the compositor
// can acknowledge lock.ready. Never relock after a confirmed session exits.
func Run(dir string) error {
	if paths.EnsureRuntime() != nil {
		return failed
	}
	guard, err := acquire()
	if errors.Is(err, syscall.EWOULDBLOCK) {
		return busy
	}
	if err != nil {
		return failed
	}
	defer guard.Close()
	state, ready := paths.Runtime("lock.state"), paths.Runtime("lock.ready")
	defer os.Remove(state)
	defer os.Remove(ready)
	if err := os.Remove(ready); err != nil && !errors.Is(err, os.ErrNotExist) {
		return failed
	}
	pid := strconv.Itoa(os.Getpid())
	if paths.WriteAtomic(state, []byte(pid+"\n")) != nil {
		return failed
	}
	if paths.File(filepath.Join(dir, "modal-lock.qml")) {
		c, err := shell.Command(dir, true)
		if err == nil {
			c.Env = append(c.Env, "KAMIMUSUBI_LOCK_PID="+pid)
			// Keep the flock alive if the runner dies before its locker.
			c.ExtraFiles = []*os.File{guard}
			_ = c.Run()
			if confirmed(pid) {
				return nil
			}
		}
	}
	if !process.Available("hyprlock") {
		return failed
	}
	if exec.Command("pidof", "hyprlock").Run() == nil {
		return external
	}
	if paths.WriteAtomic(state, []byte(pid+" fallback\n")) != nil {
		return failed
	}
	fallback := exec.Command("hyprlock")
	fallback.ExtraFiles = []*os.File{guard}
	if fallback.Run() != nil {
		return failed
	}
	return nil
}

func start(dir string) (<-chan error, error) {
	exe, err := os.Executable()
	if err != nil {
		return nil, err
	}
	// Only the wait belongs to the requesting process. Scope setup and any
	// retry must survive its confirmation timeout.
	c := exec.Command(exe, "__lock-start", dir)
	c.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
	if err := c.Start(); err != nil {
		return nil, err
	}
	done := make(chan error, 1)
	go func() { done <- c.Wait() }()
	return done, nil
}

// Launch runs in a new session. Use a separate systemd scope when available
// so that restarting the resident shell does not stop an active lock.
func Launch(dir string) error {
	if !process.Available("systemd-run") {
		return Run(dir)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	if exec.CommandContext(ctx, "systemctl", "--user", "is-system-running").Run() != nil {
		return Run(dir)
	}
	exe, err := os.Executable()
	if err != nil {
		return Run(dir)
	}
	unit := fmt.Sprintf("--unit=kamimusubi-lock-%d", os.Getpid())
	c := exec.Command("systemd-run", "--user", "--scope", "--quiet", "--collect", unit, exe, "__lock-run", dir)
	err = c.Run()
	// Exit 1 is reserved for scope creation failure. A failed locker must
	// never trigger another attempt outside the scope.
	if c.ProcessState == nil || c.ProcessState.ExitCode() == 1 {
		return Run(dir)
	}
	return err
}

func exitedWith(err error, code process.Status) bool {
	var exit *exec.ExitError
	return errors.As(err, &exit) && exit.ExitCode() == int(code)
}

func unconfirmed(message string) error {
	fmt.Fprintln(os.Stderr, "kamimusubi:", message)
	return busy
}

func Request(dir string) error {
	if err := paths.EnsureRuntime(); err != nil {
		return err
	}
	// Probing an empty guard briefly acquires it. With no published owner,
	// let runners compete directly so probes cannot block the first runner.
	var active bool
	var err error
	if paths.File(paths.Runtime("lock.state")) {
		active, err = held()
		if err != nil {
			return err
		}
	}
	var done <-chan error
	if !active {
		done, err = start(dir)
		if err != nil {
			return err
		}
	}
	failure := errors.New("unable to lock the session")
	timer := time.NewTimer(2 * time.Second)
	defer timer.Stop()
	ticker := time.NewTicker(50 * time.Millisecond)
	defer ticker.Stop()
	for {
		switch Status() {
		case "locked":
			return nil
		case "fallback":
			// hyprlock has no ready signal. Only its owner waits for the exit code.
			if done != nil {
				err := <-done
				if err == nil {
					return nil
				}
				if !exitedWith(err, busy) {
					return failure
				}
			}
			return unconfirmed("fallback lock already in progress")
		case "unlocked":
			if done == nil {
				active, err := held()
				if err != nil {
					return err
				}
				if !active {
					return failure
				}
			}
		}
		select {
		case err := <-done:
			if exitedWith(err, external) {
				return unconfirmed("hyprlock already running")
			}
			if err == nil {
				return nil
			}
			if !exitedWith(err, busy) {
				return failure
			}
			// A concurrent runner acquired the flock first. Observe its confirmation.
			done = nil
		case <-ticker.C:
		case <-timer.C:
			if active, _ := held(); active || done != nil {
				return unconfirmed("lock confirmation timed out")
			}
			return failure
		}
	}
}

// Ready is called by the modal only after WlSessionLock reports secure.
func Ready() error {
	if err := paths.CheckRuntime(); err != nil {
		return err
	}
	pid := os.Getenv("KAMIMUSUBI_LOCK_PID")
	data, err := os.ReadFile(paths.Runtime("lock.state"))
	if err != nil {
		return err
	}
	if pid == "" || string(data) != pid+"\n" || Status() != "starting" {
		return errors.New("no matching lock request")
	}
	return paths.WriteAtomic(paths.Runtime("lock.ready"), data)
}
