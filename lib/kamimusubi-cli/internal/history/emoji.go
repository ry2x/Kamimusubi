// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package history

import (
	"encoding/json"
	"fmt"
	"slices"
	"strings"

	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/atomicjson"
)

func RecordEmoji(path string, emojis []string) error {
	return atomicjson.Update(path, "emoji recent", func(state atomicjson.Object) (any, error) {
		var previous []any
		if len(state.Keys) > 0 {
			var version *float64
			if raw := state.Get("version"); raw != nil && (json.Unmarshal(raw, &version) != nil || version != nil && *version != 1) {
				return nil, fmt.Errorf("invalid emoji recent version")
			}
			if json.Unmarshal(state.Get("recent"), &previous) != nil || previous == nil {
				return nil, fmt.Errorf("invalid emoji recent format")
			}
		}
		const maxRecent = 20
		recent := make([]string, 0, maxRecent)
		add := func(s string) {
			s = strings.TrimSpace(s)
			if s != "" && len(recent) < maxRecent && !slices.Contains(recent, s) {
				recent = append(recent, s)
			}
		}
		for i := len(emojis) - 1; i >= 0; i-- {
			add(emojis[i])
		}
		for _, v := range previous {
			if s, ok := v.(string); ok {
				add(s)
			}
		}
		return struct {
			Version int      `json:"version"`
			Recent  []string `json:"recent"`
		}{1, recent}, nil
	})
}
