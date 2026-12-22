// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package cmd

import "github.com/spf13/cobra"

func Execute(argv []string) error {
	root := &cobra.Command{
		Use:           "kamimusubi",
		Short:         "Run and control the Kamimusubi desktop shell",
		Long:          "Run and control the Kamimusubi desktop shell. With no arguments, start the shell.",
		SilenceErrors: true,
		SilenceUsage:  true,
	}
	root.AddCommand(runCmd(), ipcCmd(), configCmd(), powerCmd())
	root.AddCommand(serviceCommands()...)
	root.AddCommand(lockCommands()...)
	root.AddCommand(helperCommands()...)
	args := argv[1:]
	if len(args) == 0 {
		args = []string{"run"}
	}
	root.SetArgs(args)
	return root.Execute()
}

func command(use, short string, args cobra.PositionalArgs, run func([]string) error) *cobra.Command {
	return &cobra.Command{
		Use:               use,
		Short:             short,
		Args:              args,
		ValidArgsFunction: cobra.NoFileCompletions,
		RunE:              func(_ *cobra.Command, args []string) error { return run(args) },
	}
}

func action(use, short string, run func() error) *cobra.Command {
	return command(use, short, cobra.NoArgs, func([]string) error { return run() })
}

func directory(use, short string, run func(string) error) *cobra.Command {
	c := command(use, short, cobra.MaximumNArgs(1), func(args []string) error {
		if len(args) == 0 {
			return run("")
		}
		return run(args[0])
	})
	c.ValidArgsFunction = func(_ *cobra.Command, args []string, _ string) ([]string, cobra.ShellCompDirective) {
		if len(args) > 0 {
			return nil, cobra.ShellCompDirectiveNoFileComp
		}
		return nil, cobra.ShellCompDirectiveFilterDirs
	}
	return c
}
