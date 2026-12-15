// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package cmd

import (
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/shell"
	"github.com/spf13/cobra"
)

func runCmd() *cobra.Command {
	return directory("run [DIR]", "Run Quickshell using DIR, KAMIMUSUBI_DIR or the installed shell", shell.Run)
}
