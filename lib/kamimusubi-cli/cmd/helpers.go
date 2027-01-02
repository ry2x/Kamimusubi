// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package cmd

import (
	"fmt"
	"strings"

	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/audio"
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/config"
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/history"
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/shell"
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/wallpaper"
	"github.com/spf13/cobra"
)

func helperCommands() []*cobra.Command {
	record := func(use string, save func(string, []string) error) *cobra.Command {
		return command(use, "", cobra.MinimumNArgs(2), func(args []string) error {
			for _, key := range args[1:] {
				if strings.TrimSpace(key) == "" {
					return fmt.Errorf("empty history entry")
				}
			}
			return save(args[0], args[1:])
		})
	}
	helpers := []*cobra.Command{
		command("__launch COMMAND [ARG...]", "", cobra.MinimumNArgs(1), shell.Launch),
		command("__config-patch PATH JSON", "", cobra.ExactArgs(2), func(args []string) error { return config.Patch(args[0], args[1]) }),
		record("__app-history PATH ID...", history.RecordApps),
		record("__emoji-recent PATH EMOJI...", history.RecordEmoji),
		command("__mic-level DEVICE", "", cobra.ExactArgs(1), func(args []string) error { return audio.Level(args[0]) }),
		command("__wallpaper-scan DIR CACHE", "", cobra.ExactArgs(2), func(args []string) error { return wallpaper.Scan(args[0], args[1]) }),
	}
	for _, c := range helpers {
		c.Hidden = true
	}
	return helpers
}
