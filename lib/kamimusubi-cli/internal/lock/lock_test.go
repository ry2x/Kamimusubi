// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package lock

import (
	"os"
	"strconv"
	"testing"

	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/paths"
)

func TestRequireGuardAndMatchingAcknowledgement(t *testing.T) {
	t.Setenv("XDG_RUNTIME_DIR", t.TempDir())
	if err := paths.EnsureRuntime(); err != nil {
		t.Fatal(err)
	}
	pid := strconv.Itoa(os.Getpid())
	write := func(name, value string) {
		t.Helper()
		if err := paths.WriteAtomic(paths.Runtime(name), []byte(value+"\n")); err != nil {
			t.Fatal(err)
		}
	}
	expect := func(want string) {
		t.Helper()
		if got := Status(); got != want {
			t.Fatalf("status %q, want %q", got, want)
		}
	}
	write("lock.state", pid)
	write("lock.ready", "1")
	expect("unlocked")
	guard, err := acquire()
	if err != nil {
		t.Fatal(err)
	}
	defer guard.Close()
	expect("starting")
	t.Setenv("KAMIMUSUBI_LOCK_PID", "invalid")
	if Ready() == nil {
		t.Fatal("acknowledged wrong PID")
	}
	expect("starting")
	t.Setenv("KAMIMUSUBI_LOCK_PID", pid)
	if err := Ready(); err != nil {
		t.Fatal(err)
	}
	expect("locked")
	write("lock.state", pid+" fallback")
	expect("fallback")
	write("lock.state", "0")
	expect("unlocked")
}
