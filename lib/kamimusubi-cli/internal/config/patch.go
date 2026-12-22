// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package config

import (
	"encoding/json"
	"fmt"
	"unicode/utf8"

	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/atomicjson"
)

func Patch(path, payload string) error {
	var patch atomicjson.Object
	if !utf8.ValidString(payload) || json.Unmarshal([]byte(payload), &patch) != nil {
		return fmt.Errorf("invalid patch JSON: expected an object of sections")
	}
	updates := make(map[string]atomicjson.Object)
	for _, name := range patch.Keys {
		var fields atomicjson.Object
		if json.Unmarshal(patch.Get(name), &fields) != nil {
			return fmt.Errorf("patch section '%s' must be a JSON object", name)
		}
		updates[name] = fields
	}
	return atomicjson.Update(path, "config", func(config atomicjson.Object) (any, error) {
		for _, name := range patch.Keys {
			var fields atomicjson.Object
			if old := config.Get(name); old != nil && json.Unmarshal(old, &fields) != nil {
				return nil, fmt.Errorf("config section '%s' must be a JSON object", name)
			}
			for _, key := range updates[name].Keys {
				fields.Set(key, updates[name].Get(key))
			}
			merged, err := fields.MarshalJSON()
			if err != nil {
				return nil, err
			}
			config.Set(name, merged)
		}
		return config, nil
	})
}
