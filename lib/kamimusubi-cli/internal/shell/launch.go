// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package shell

import (
	"context"
	"os/exec"
	"time"

	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/process"
)

// Launch enters a fresh scope before the app can fork. Exec keeps the real
// exit status observable by callers such as the update manager.
func Launch(argv []string) error {
	if userManagerAvailable() {
		args := []string{"--user", "--scope", "--quiet", "--collect", "--expand-environment=no", "--"}
		return process.Exec(exec.Command("systemd-run", append(args, argv...)...))
	}
	// Only fall back before attempting a launch. An error after exec may be
	// the application's own exit status and must never trigger a second run.
	return process.Exec(exec.Command(argv[0], argv[1:]...))
}

func userManagerAvailable() bool {
	if !process.Available("systemd-run") {
		return false
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	// A degraded manager can still create scopes.
	return exec.CommandContext(ctx, "systemctl", "--user", "show", "--property=Version").Run() == nil
}
