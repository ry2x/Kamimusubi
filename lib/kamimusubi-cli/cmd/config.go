// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package cmd

import (
	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/config"
	"github.com/spf13/cobra"
)

func configCmd() *cobra.Command {
	return action("init-config", "Create personal configuration if missing", config.Init)
}
