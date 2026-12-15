// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package cmd

import (
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/power"
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/process"
	"github.com/spf13/cobra"
)

func powerCmd() *cobra.Command {
	c := command("__power ACTION [DIR]", "", cobra.RangeArgs(1, 2), func(args []string) error {
		if args[0] == "check" && len(args) == 2 {
			power.Check(args[1])
			return nil
		}
		if len(args) != 1 {
			return process.Status(2)
		}
		return power.Action(args[0])
	})
	c.Hidden = true
	return c
}
