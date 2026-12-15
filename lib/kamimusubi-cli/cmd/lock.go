// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package cmd

import (
	"fmt"

	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/lock"
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/paths"
	"github.com/spf13/cobra"
)

func lockCommands() []*cobra.Command {
	request := action("lock", "Lock the session with a hyprlock fallback", func() error { return lock.Request(paths.Active()) })
	// QML passes its own checkout explicitly, even when started directly with qs.
	local := command("__lock DIR", "", cobra.ExactArgs(1), func(args []string) error { return lock.Request(args[0]) })
	launcher := command("__lock-start DIR", "", cobra.ExactArgs(1), func(args []string) error { return lock.Launch(args[0]) })
	runner := command("__lock-run DIR", "", cobra.ExactArgs(1), func(args []string) error { return lock.Run(args[0]) })
	status := action("__lock-status", "", func() error { fmt.Println(lock.Status()); return nil })
	ready := action("__lock-ready", "", lock.Ready)
	internal := []*cobra.Command{local, launcher, runner, status, ready}
	for _, c := range internal {
		c.Hidden = true
	}
	return append([]*cobra.Command{request}, internal...)
}
