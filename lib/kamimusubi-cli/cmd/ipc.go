// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package cmd

import (
	"maps"
	"slices"

	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/shell"
	"github.com/spf13/cobra"
)

// Suggestions mirror Kamimusubi's core/Ipc.qml. Unknown handlers are valid.
var handlers = map[string][]string{
	"shell":      {"reload", "status"},
	"launcher":   {"record"},
	"lock":       {"lock", "status"},
	"panel":      {"toggle", "close"},
	"remote":     {"enter", "release", "status"},
	"audio":      {"up", "down", "mute", "micMute"},
	"brightness": {"up", "down", "refresh", "dim", "restore"},
	"caffeine":   {"toggle", "status"},
	"wallpaper":  {"pause", "resume", "random", "status"},
	"record":     {"toggle", "toggleSilent", "toggleAudio", "stop"},
	"updates":    {"launch", "refresh", "status"},
}

func ipcCmd() *cobra.Command {
	c := command("ipc TARGET FUNCTION [ARGS...]", "Call a Kamimusubi IPC handler", cobra.MinimumNArgs(2), func(args []string) error {
		return shell.IPC(args...)
	})
	c.Flags().SetInterspersed(false)
	c.ValidArgsFunction = func(_ *cobra.Command, args []string, _ string) ([]string, cobra.ShellCompDirective) {
		var choices []string
		switch len(args) {
		case 0:
			choices = slices.Sorted(maps.Keys(handlers))
		case 1:
			choices = handlers[args[0]]
		case 2:
			if args[0] == "panel" && args[1] == "toggle" {
				choices = []string{"launcher", "clipboard", "notifications", "control-center", "wallpaper", "emoji", "power", "tray"}
			}
		}
		return choices, cobra.ShellCompDirectiveNoFileComp
	}
	return c
}
