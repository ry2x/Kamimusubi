// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package history

import (
	"cmp"
	"encoding/json"
	"fmt"
	"slices"
	"strings"

	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/atomicjson"
)

// Equal scores retain their previous order, including at the 100-entry cutoff.
// A Go map alone would lose that order on both read and write.
type ranking struct {
	keys   []string
	scores map[string]float64
}

func loadRanking(state atomicjson.Object) (ranking, error) {
	var version float64
	_ = json.Unmarshal(state.Get("version"), &version)
	if scores := state.Get("scores"); scores != nil {
		if scores[0] == '{' {
			if version != 2 {
				return ranking{}, fmt.Errorf("unsupported history version")
			}
			if err := json.Unmarshal(scores, &state); err != nil {
				return ranking{}, err
			}
		} else if version == 2 {
			return ranking{}, fmt.Errorf("invalid version 2 scores")
		}
	}
	r := ranking{scores: make(map[string]float64)}
	for _, key := range state.Keys {
		raw := state.Get(key)
		id := strings.TrimSuffix(strings.TrimSpace(key), ".desktop")
		var score float64
		if id == "" || json.Unmarshal(raw, &score) != nil || score <= 0 {
			continue
		}
		if _, ok := r.scores[id]; !ok {
			r.keys = append(r.keys, id)
		}
		r.scores[id] += score
	}
	return r, nil
}

func (r *ranking) launch(id string) {
	for _, key := range r.keys {
		r.scores[key] *= 0.99
	}
	if _, ok := r.scores[id]; !ok {
		r.keys = append(r.keys, id)
	}
	r.scores[id]++
	slices.SortStableFunc(r.keys, func(a, b string) int { return cmp.Compare(r.scores[b], r.scores[a]) })
	for len(r.keys) > 0 {
		i := len(r.keys) - 1
		if i < 100 && r.scores[r.keys[i]] > 0.0001 {
			break
		}
		delete(r.scores, r.keys[i])
		r.keys = r.keys[:i]
	}
}

func RecordApps(path string, ids []string) error {
	return atomicjson.Update(path, "app history", func(data atomicjson.Object) (any, error) {
		rank, err := loadRanking(data)
		if err != nil {
			return nil, err
		}
		for _, id := range ids {
			rank.launch(id)
		}
		var scores atomicjson.Object
		for _, key := range rank.keys {
			raw, err := json.Marshal(rank.scores[key])
			if err != nil {
				return nil, err
			}
			scores.Set(key, raw)
		}
		return struct {
			Version int               `json:"version"`
			Scores  atomicjson.Object `json:"scores"`
		}{2, scores}, nil
	})
}
