// SPDX-FileCopyrightText: 2026 Ry2X
// SPDX-License-Identifier: GPL-3.0-or-later

package config

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"

	"github.com/ry2x/Kamimusubi/lib/kamimusubi-cli/internal/paths"
)

func Init() error {
	name := os.Getenv("KAMIMUSUBI_CONFIG")
	if name == "" {
		dir, err := paths.ConfigHome()
		if err != nil {
			return err
		}
		name = filepath.Join(dir, "kamimusubi", "config.json")
	}
	existing := func() error {
		fmt.Println("Config already exists:", name)
		return nil
	}
	if _, err := os.Lstat(name); err == nil {
		return existing()
	} else if !errors.Is(err, os.ErrNotExist) {
		return err
	}
	template := filepath.Join(paths.Active(), "config.json.template")
	if !paths.File(template) {
		template = filepath.Join(paths.Installed, "config.json.template")
	}
	data, err := os.ReadFile(template)
	if err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Dir(name), 0755); err != nil {
		return err
	}
	file, err := os.OpenFile(name, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
	if errors.Is(err, os.ErrExist) {
		return existing()
	}
	if err != nil {
		return err
	}
	_, err = file.Write(data)
	closeErr := file.Close()
	if err != nil {
		return err
	}
	if closeErr != nil {
		return closeErr
	}
	fmt.Println("Created config:", name)
	return nil
}
