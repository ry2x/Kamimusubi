# Development

[Home](../README.md) · [Commands](Commands.md) · [Troubleshooting](Troubleshooting.md)

Start with a working [Mikahayahi installation](../README.md#installation). The installer builds Kamimusubi from a temporary clone. Keep a separate checkout for development.

## Work on QML

Clone Kamimusubi into a permanent development directory. From the repository root, switch the user service to your checkout and verify the active directory.

```bash
git clone https://github.com/ry2x/Kamimusubi.git
cd Kamimusubi
kamimusubi dev "$PWD"
kamimusubi status
```

Development mode points the service at your local QML through a systemd user drop-in. Quickshell reloads edits from the checkout. The installed files in `/usr/share/kamimusubi` stay intact. Run `kamimusubi prod` to return to them before moving or deleting your checkout.

For QML editing in VS Code with the Qt QML extension, the workspace settings add Arch Linux's `/usr/lib/qt6/qml` module path to the QML language server. If import warnings persist after opening the workspace, restart the QML language server. On a system with Qt installed elsewhere, change `qt-qml.qmlls.additionalImportPaths` to that installation's QML directory.

Run the project-wide check for unqualified QML access with the Qt 6 linter:

```bash
./tools/lint-qml.sh
```

The check uses local type metadata for Quickshell's dynamically registered Hyprland API. Set `QMLLINT` or `QT_QML_IMPORT_PATH` if Qt 6 is installed outside the Arch Linux defaults.

Format QML, Go, and shell files across the repository (or verify them without modifying files) using Qt 6 `qmlformat`, `gofmt`, and `shfmt`:

```bash
./tools/format.sh
./tools/format.sh --check
```

QML formatting rules live in `.qmlformat.ini`. Set `QMLFORMAT`, `GOFMT`, or `SHFMT` to override the tool paths. To enable the repository's pre-commit formatting check locally, point Git at `.githooks`:

```bash
git config core.hooksPath .githooks
```

Both modes run the installed CLI. Rebuild it before using a checkout that changes the shell’s internal commands. It records the active QML directory in `$XDG_RUNTIME_DIR/kamimusubi/shell-dir`. Both `kamimusubi ipc` and Mikahayahi's keybindings use this path to reach the active shell.

## Rebuild the package

For Go CLI changes, rebuild the package from the repository root. The build requires Go 1.23 or later. To test without installing, use the [CLI development checks](https://github.com/ry2x/Kamimusubi/blob/main/lib/kamimusubi-cli/README.md#development-checks).

```bash
(cd packaging/kamimusubi && makepkg -sif)
systemctl --user daemon-reload
kamimusubi restart
```

The restart preserves the selected mode. Python is required for package checks only. Package checks run Go tests, `go vet`, zsh completion validation and the Python test suite. To also run the opt-in isolated QML integration test against a compiled `mikahayahi` 0.3.0+ binary, set `MIKAHAYAHI_TEST_BIN=/path/to/mikahayahi` when running `python -B -m unittest discover -s tests`. The [PKGBUILD](https://github.com/ry2x/Kamimusubi/blob/main/packaging/kamimusubi/PKGBUILD) lists build, runtime and optional dependencies.

| Installed path                              | Contents                                                                           |
| ------------------------------------------- | ---------------------------------------------------------------------------------- |
| `/usr/share/kamimusubi/`                    | QML entry points, modules, services, CAVA configuration and configuration template |
| `/usr/bin/kamimusubi`                       | Go and Cobra CLI                                                                   |
| `/usr/lib/qt6/qml/Kamimusubi/Skwd/`         | Private Qt Quick module for live lock wallpapers                                   |
| `/usr/lib/systemd/user/kamimusubi.service`  | User service for the resident shell                                                |
| `/usr/share/zsh/site-functions/_kamimusubi` | Command, path, IPC and panel completion                                            |
| `/usr/share/doc/kamimusubi/`                | README, guides and CLI development notes                                           |

## Shell processes

The resident shell starts from `shell.qml`. Its Qt 6 renderer defaults to Vulkan and the basic render loop. The launcher, clipboard, emoji picker and wallpaper selector run in separate Quickshell processes. Their `modal-*.qml` processes exit when the overlay closes, releasing their graphics and memory allocations.

Use `Config.launchApp(argv)` for external applications. The CLI runs `systemd-run --user --scope` before the application can create children, so its processes and memory stay outside `kamimusubi.service`. Use `Config.appCommand(argv)` with a QML `Process` when the shell needs to observe exit, as it does for the updater. If the runner or user manager is unavailable, the CLI launches directly. It never retries after invoking the runner.

The launcher passes desktop IDs to `gtk-launch`. For `Terminal=true` entries with a command, it runs the parsed arguments in `$TERMINAL` (default `kitty`) with the desktop entry's working directory. Only new launches benefit from scope separation. Before restarting an older service, save work and close applications that still have processes listed under `systemctl --user status kamimusubi.service`.

The lock screen runs `modal-lock.qml` in a transient `kamimusubi-lock-*.scope` under the user service manager. The independent scope keeps the lock alive across restarts of `kamimusubi.service`. A file lock prevents duplicate launchers. The locker uses Wayland's `ext-session-lock-v1` through `WlSessionLock` and PAM's `/etc/pam.d/login` configuration. See [lock confirmation](Commands.md#lock-confirmation) before integrating with idle or sleep hooks.

The CLI selects OpenGL for the locker so the [skwd Qt item](https://github.com/liixini/skwd-paper-plasma/tree/v1.0.0-beta.29) can import GPU frames from `skwd-paper-v2 present-plasma`. The package builds the item and its shared worker pool with CMake, without a Plasma desktop dependency. Rebuild the package before testing this feature in development mode. The locker queries skwd after lock confirmation and loads the module only for motion sources. The packaged patch disables pointer forwarding and exposes frame and failure state to QML.

## Desktop dependencies

Mikahayahi supplies the desktop integrations. Check these packages when investigating a missing feature.

| Feature                                     | Packages                                                                                                               |
| ------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| Wallpaper library, video and WE integration | `mikahayahi-cli` (`>= 0.3.0`; older or missing CLI uses static-image fallback), `libvips` for thumbnails               |
| Wallpaper transitions and motion playback   | `skwd-paper-bin` (GPU transitions, video/WE playback and `capture-scenes`), optional `awww` fallback for static images |
| Steam Workshop downloads                    | `steamcmd` (optional; individual downloads via `mikahayahi wallpaper workshop` without subscribing)                    |
| Drawing transitions                         | `skwd-deck-bin` and `skwd-drawing-model`                                                                               |
| Screenshots and recording                   | `hyprcrop` and `wf-recorder`                                                                                           |
| Clipboard previews                          | `cliphist`, `wl-clipboard`, `libvips` for `vipsthumbnail`                                                              |
| Display brightness                          | `ddcutil` with access to the `i2c` group, or `brightnessctl`                                                           |
| Wi-Fi and Bluetooth                         | `networkmanager`, `nm-connection-editor`, `bluez` and `blueman`                                                        |
| Power profiles and fallback locker          | `power-profiles-daemon` and `hyprlock`                                                                                 |
| Package updates                             | `paru` and `par_tui`                                                                                                   |
