// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package atomicjson

import (
	"bytes"
	"encoding/json"
	"fmt"
)

// Object retains the user's config order and the tie order of launcher scores.
// Raw values also let us patch settings without rounding unrelated numbers.
type Object struct {
	Keys   []string
	fields map[string]json.RawMessage
}

func (o Object) Get(key string) json.RawMessage { return o.fields[key] }

func (o *Object) Set(key string, value json.RawMessage) {
	if o.fields == nil {
		o.fields = make(map[string]json.RawMessage)
	}
	if _, ok := o.fields[key]; !ok {
		o.Keys = append(o.Keys, key)
	}
	o.fields[key] = value
}

func (o *Object) UnmarshalJSON(data []byte) error {
	dec := json.NewDecoder(bytes.NewReader(data))
	if token, err := dec.Token(); err != nil || token != json.Delim('{') {
		return fmt.Errorf("expected a JSON object")
	}
	*o = Object{}
	for dec.More() {
		key, err := dec.Token()
		if err != nil {
			return err
		}
		var value json.RawMessage
		if err = dec.Decode(&value); err != nil {
			return err
		}
		o.Set(key.(string), value)
	}
	_, err := dec.Token()
	return err
}

func (o Object) MarshalJSON() ([]byte, error) {
	var b bytes.Buffer
	b.WriteByte('{')
	for i, key := range o.Keys {
		if i > 0 {
			b.WriteByte(',')
		}
		name, _ := json.Marshal(key)
		b.Write(name)
		b.WriteByte(':')
		b.Write(o.fields[key])
	}
	b.WriteByte('}')
	return b.Bytes(), nil
}
