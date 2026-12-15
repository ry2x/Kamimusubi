// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package cmd

import (
	"os"
	"reflect"
	"regexp"
	"testing"
)

func TestSuggestionsFollowIpcQML(t *testing.T) {
	data, err := os.ReadFile("../../../core/Ipc.qml")
	if err != nil {
		t.Fatal(err)
	}
	declarations := regexp.MustCompile(`(?m)^\s*(?:target:\s*"([\w-]+)"|function\s+(\w+)\()`)
	actual := map[string][]string{}
	var target string
	for _, match := range declarations.FindAllStringSubmatch(string(data), -1) {
		if match[1] != "" {
			target = match[1]
			actual[target] = nil
		} else {
			actual[target] = append(actual[target], match[2])
		}
	}
	if !reflect.DeepEqual(actual, handlers) {
		t.Fatalf("update IPC completions to match %v", actual)
	}
}

func TestRejectIncompleteCommands(t *testing.T) {
	t.Setenv("PATH", t.TempDir())
	t.Setenv("XDG_RUNTIME_DIR", t.TempDir())
	for _, args := range [][]string{{"ipc", "panel"}, {"dev", "a", "b"}, {"lock", "x"}, {"__power", "check"}, {"__power", "suspend", "extra"}, {"unknown"}} {
		if err := Execute(append([]string{"kamimusubi"}, args...)); err == nil {
			t.Errorf("accepted %q", args)
		}
	}
}
