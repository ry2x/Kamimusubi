// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package service

import "testing"

func TestReadExistingDropIn(t *testing.T) {
	for line, want := range map[string]string{
		`Environment="KAMIMUSUBI_DIR=/tmp/dev directory"`:     "/tmp/dev directory",
		`Environment=KAMIMUSUBI_DIR=/tmp/dev`:                 "/tmp/dev",
		`Environment="KAMIMUSUBI_DIR=/tmp/dev %% \"quoted\""`: `/tmp/dev % "quoted"`,
		"Environment=UNRELATED=true":                          "unknown",
	} {
		if got := configured("[Service]\n" + line + "\n"); got != want {
			t.Errorf("got %q, want %q", got, want)
		}
	}
}
