// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package cmd

import (
	"fmt"

	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/paths"
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/service"
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/shell"
	"github.com/spf13/cobra"
)

func serviceCommands() []*cobra.Command {
	return []*cobra.Command{
		directory("dev [DIR]", "Switch the service to a local checkout (default: current directory)", service.Dev),
		action("prod", "Switch the service to the installed shell", service.Prod),
		action("restart", "Restart the user service", service.Restart),
		action("status", "Show configured mode, active directory and service status", service.Status),
		action("reload", "Reload configuration and theme via IPC", func() error { return shell.IPC("shell", "reload") }),
		action("path", "Print the active shell directory", func() error { fmt.Println(paths.Active()); return nil }),
	}
}
