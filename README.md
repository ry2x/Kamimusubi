# Kamimusubi

A Wayland desktop shell built with [Quickshell](https://quickshell.org/) (Qt 6 / QML, Vulkan RHI) for Arch Linux and Hyprland, designed to work standalone or paired with [Mikahayahi](https://github.com/ry2x/Mikahayahi).

## Features

- **Left Sidebar (`44px`)**: Per-monitor bar with 3-tier height density (`Regular` / `Compact` / `Minimal`), elastic workspace dots, horizontal scroll indicator, weather & clock pill, system updates counter (left-click details / right-click updater + auto-reload), Wi-Fi, Fcitx5 / System Tray popover, CPU/RAM/GPU glance, volume, optional battery, and icon tooltips.
- **Control Center & Top OSD**: Quick toggles (Wi-Fi, Bluetooth, Power Profile, 3-mode Caffeine persisted across shell restarts in tmpfs), animated top-center OSD for volume/brightness/mute/modes, real-time PipeWire FFT audio spectrum media card, live on-demand microphone input VU meter, volume & all-monitor brightness sliders, screenshot (`hyprcrop`) / screen recording (`wf-recorder`), plus 12 animated subpages (`Wi-Fi`, `Bluetooth`, `Power Mode`, `Caffeine`, `Audio`, `Display & Brightness`, `Media`, `Resources` with CPU/GPU temps, GB RAM, VRAM, storage & top processes, `System Updates`, `Battery`, `Power`, `Settings`).
- **Notification Center & Banners**: Slide-in desktop alert stack with hover-paused timers, same-app notification stacking inside the center, animated DND bell & duration timers, 5-second Undo Clear All, persistent per-app mute & notification preferences, plus left context column (Local time, Calendar, Weather, IANA World clocks).
- **Process-Isolated Modals**: Heavy overlays run as standalone one-shot `qs` processes that exit immediately on close, returning GPU/RAM allocations back to the OS:
  - **Application Launcher** (`modal-launcher.qml`): ImageMagick diagonal-cut wallpaper artwork, frecency history with per-launch aging (`0.99`), multi-keyword search, Google fallback row, and IME preedit handling.
  - **Clipboard History** (`modal-clipboard.qml`): `cliphist` + `wl-copy` integration, `vipsthumbnail` WebP list thumbnails, full text & image preview, type filters, verified deletion/clear recovery flows, and confirmation modal.
  - **Emoji Picker** (`modal-emoji.qml`): Packaged Unicode CLDR catalog (English + Japanese search), 10-category icon strip (`Recent` + 9 Unicode groups), virtualized 10-column grid with keyboard navigation (`← ↑ ↓ →`, `Tab`, `Enter`, `Esc`), live Preview pane (glyph, name, Unicode, keywords, copy action), and atomic MRU recent history persisted to `~/.local/state/kamimusubi/emoji-recent.json`.
  - **Wallpaper Selector** (`modal-wallpaper.qml`): Animated 3D coverflow selector with pre-cached WebP thumbnails, mixed-monitor detection, search, folder picker, and searchable `skwd-paper-v2` transition & duration picker (persisted in tmpfs until reboot; opt-in `Drawing` / `Drawing (Rainbow)` when `skwd-deck-bin` + `skwd-drawing-model` are installed).
  - **Session Lock Screen** (`modal-lock.qml`): Native Wayland `ext-session-lock-v1` (`WlSessionLock`) + PAM (`/etc/pam.d/login`) lock screen launched inside an independent `systemd --user` scope (`kamimusubi lock`) so restarting or crashing `kamimusubi.service` never tears down an active lock. Displays Matugen-themed contrast scrims over the active wallpaper, clock/date/weather, compact 40-band CAVA media player (or configurable bottom-left quote when idle), mic & volume controls with hover popovers, and notification count only.
- **Live Matugen Theme & Config**: Watches `~/.cache/kamimusubi/theme.json` and `~/.config/kamimusubi/config.json` via `FileView` for instant live updates.
- **On-Demand Remote Display**: Virtual `RMT-1` output stays dormant locally and activates only via `remote enter` / `remote release` IPC.

## Installation (Arch Linux PKGBUILD)

Kamimusubi is packaged as an Arch Linux package (`packaging/kamimusubi/PKGBUILD`) that installs:

- `/usr/share/kamimusubi/` — QML shell, modals, helper scripts, and `config.json.template`
- `/usr/bin/kamimusubi` — Go + Cobra CLI for running the shell, IPC, locking and switching between `prod` and `dev` modes
- `/usr/share/zsh/site-functions/_kamimusubi` — zsh completion for commands, paths, IPC handlers and panel names
- `/usr/lib/systemd/user/kamimusubi.service` — `systemd --user` service unit

```bash
git clone https://github.com/ry2x/Kamimusubi.git
cd Kamimusubi/packaging/kamimusubi
makepkg -si
```

Go 1.23 or later is needed only at build time. The package checks run the Go and Python test suites and validate zsh completion. See the [CLI README](lib/kamimusubi-cli/README.md) for local builds and checks.

Initialize your personal config (outside any repo/Stow directory) and enable the service:

```bash
kamimusubi init-config
systemctl --user daemon-reload
systemctl --user enable --now kamimusubi.service
```

### Optional Packages (AUR / Hardware-Specific)

Core runtime dependencies (`quickshell`, `systemd`, `procps-ng`, `bash`, `hyprland`, `matugen`, `python`, `cava`, `jq`, `imagemagick`, `libvips`, `cliphist`, `wl-clipboard`, `wf-recorder`, `slurp`, `zenity`, `pipewire`, `wireplumber`, `libpulse`, `libcanberra`, `gtk3`, `playerctl`, `pacman-contrib`, `pam`, `util-linux`, `inter-font`, `noto-fonts-cjk`, `noto-fonts-emoji`, `ttf-jetbrains-mono-nerd`) are declared in `PKGBUILD` `depends`.

Optional packages declared in `optdepends`:

- Wallpaper transitions: `skwd-paper-bin` (or `awww` fallback)
- AI Drawing transitions (opt-in): `skwd-deck-bin` + `skwd-drawing-model` (pre-generate caches with `mikahayahi theme bake-drawing`)
- Screenshot capture: `hyprcrop`
- Monitor brightness: `ddcutil` (desktop monitors; requires `i2c` group) and/or `brightnessctl` (laptop backlights)
- System controls: `power-profiles-daemon`, `networkmanager`, `bluez`, `paru`, `par_tui`

### Wi-Fi and Bluetooth

Mikahayahi supplies NetworkManager, BlueZ, `nm-connection-editor` and Blueman. Control Center uses Quickshell's native Wi-Fi connection API and asks for a personal network password only when required. Configure new enterprise networks in advanced settings. Bluetooth passkey confirmation uses the BlueZ agent provided by `blueman-applet`.

When more than one adapter is available, select one at the top of the corresponding page. Wi-Fi power affects all radios managed by NetworkManager. Bluetooth power, scanning and device lists follow the selected adapter. Closing a page releases its scans and clears Wi-Fi credentials from the form.

## Development Workflow (`dev` / `prod` Mode)

You can keep the `kamimusubi` package installed for normal use and switch `kamimusubi.service` to a local git checkout whenever developing — without modifying `/usr/share/kamimusubi`:

```bash
# Switch systemd user service to a local checkout (hot-reload edits immediately)
kamimusubi dev /path/to/Kamimusubi

# Check active mode, running shell path, and service status
kamimusubi status

# Switch back to the installed package (/usr/share/kamimusubi)
kamimusubi prod
```

`kamimusubi run` records the active shell path in `$XDG_RUNTIME_DIR/kamimusubi/shell-dir`, so `kamimusubi ipc ...` (and Hyprland keybinds via `mikahayahi ipc ...`) automatically target whichever instance (`prod` or `dev`) is currently running.

The service always runs the installed CLI. Rebuild and upgrade the package after changing Go code or updating from the Bash CLI. Restart the service to reload QML and preserve the selected mode.

```bash
cd /path/to/Kamimusubi/packaging/kamimusubi
makepkg -sif
systemctl --user daemon-reload
kamimusubi restart
```

## Configuration

Run `kamimusubi init-config` to create a personal configuration from the packaged template. The CLI and shell use `$KAMIMUSUBI_CONFIG` when set, then `$XDG_CONFIG_HOME/kamimusubi/config.json`, falling back to `~/.config/kamimusubi/config.json`. Provide the same environment to the CLI and the user service. Control Center → Settings shows the active path.

The shell watches the file and keeps the last valid settings if the JSON is incomplete or invalid. Fix the file and save it again to reload. If an edit from Notification Settings or the Wallpaper Selector fails to save, choose **Retry** in that view after resolving the error.

The Wallpaper Selector and `mikahayahi-theme random` use `$MIKAHAYAHI_WALLPAPER_DIR` first, then `wallpaper.directory`, then `~/Pictures/Wallpapers`. While the environment override is set, folder selection is disabled and other edits preserve the configured directory.

All fields are optional. Removing a key from a valid configuration restores its default.

- `brightness.backend`: `"auto"` | `"ddcutil"` | `"brightnessctl"`
- `battery.show`: `"auto"` | `true` | `false`
- `weather.location`: Location name for `wttr.in` (empty for IP auto-detect)
- `notifications`: `maxCount`, `showBanners`, `playSounds`, `allowCriticalInDnd`, `mutedApps` (synced bidirectionally with the Notification Settings UI; notification content is always hidden while locked per Wayland `ext-session-lock-v1` privacy rules, while non-transient notifications remain in Notification Center history after unlock)
- `externalApps`: `audioControl`, `bluetoothSettings`, `wifiSettings`, `updateManager`, `systemMonitor`, `configEditor`, `gtkSettings`, `qtSettings`
- `worldClocks`: List of `{ "label": "...", "tz": "Area/City" }` IANA timezones
- `recorder`: `savePath`, `filenameFormat`, `recordAudio`, `audioSource` (`"system"` | `"mic"`)
- `profile`: `avatarPath` (default `"~/.face"`), `handle`, `os`
- `wallpaper`: `directory`, `autoRandom`, `intervalMinutes`, `transition` (default `"random"`), `transitionDurationMs` (`0` = preset auto; interactive changes in the Wallpaper Selector persist in `$XDG_RUNTIME_DIR/kamimusubi/wallpaper-transition.json` until reboot)
- `lock`: `quoteIcon` (Nerd Font glyph, default `󰙴`), `quoteTitle`, `quoteSubtitle` (shown bottom-left on the Lock Screen when no media player is active)
- `remote.outputName`: Virtual output name (default `"RMT-1"`)

### Session Lock Screen & Mikahayahi Integration

`kamimusubi lock` launches `modal-lock.qml` inside a transient `systemd --user` scope (`kamimusubi-lock-*.scope`) protected by `flock` to prevent duplicate instances and survive `kamimusubi.service` restarts. It authenticates against `/etc/pam.d/login` (`pambase` / `pam`) and falls back to `hyprlock` if startup fails.

The Power menu, `kamimusubi ipc lock lock` and `kamimusubi lock` share one launcher. IPC returns `starting` on acceptance. Poll `kamimusubi ipc lock status` for `starting`, `locked` (compositor confirmation), `fallback` (hyprlock running), `failed`, `timeout` or `unlocked`. The shell suppresses banners during startup and fallback.

The CLI waits up to two seconds for confirmation. Exit 2 means a request is still unconfirmed. Do not launch another locker in response. A startup failure triggers hyprlock once under the same lock. Since hyprlock has no readiness acknowledgement, its owner waits for it to exit. Exit 1 indicates failure.

When switching from `hyprlock` in [Mikahayahi](https://github.com/ry2x/Mikahayahi), wire both keybinds and idle/sleep hooks to `mikahayahi lock` (which invokes `kamimusubi lock` with `hyprlock` fallback):

- `base/.config/hypr/modules/keybinds/power.lua`: `Super + L` → `mikahayahi lock`
- `base/.config/hypr/hypridle.conf`: `lock_cmd = mikahayahi lock`
- Reload Hyprland (`hyprctl reload`) and restart `hypridle.service` (`systemctl --user restart hypridle.service`)

Control Center and the lock screen share the chosen MPRIS service name in `$XDG_RUNTIME_DIR/kamimusubi/media-player`. The file contains no track metadata. If the selected player is unavailable, the first playing source takes priority, followed by the first available source.

While locked, desktop notification banners are suppressed and only the notification count is shown on the lock screen (sender, title, body, images, and actions are never shown while locked); normal notifications received while locked remain in Notification Center history once unlocked.

### Power menu

Opening Power checks the availability of the session locker and Hyprland, then asks systemd-logind about suspend, restart and power off. Disabled actions show the reason. Actions requiring authorization remain selectable. Log out, Restart and Shut down require confirmation. A failed request displays the action name and “Failed” in the OSD.

### Notification sounds

With **Play sounds** enabled, Kamimusubi uses `canberra-gtk-play` to play the sender’s local `sound-file` (absolute path) or themed `sound-name`. Notifications without a sound hint stay silent. A sender’s `suppress-sound` flag and per-app mute always take precedence. Do Not Disturb permits critical sounds only when **Allow critical alerts in DND** is on.

Sounds work independently of banners. Reloading the shell does not replay old alerts. While a sound is playing, new notifications still appear without overlapping audio.

### Launcher history

External launchers can report a desktop ID once per application launch with `kamimusubi ipc launcher record kitty.desktop`. The call records usage only. The ID may omit the final `.desktop`. Both paths share `$XDG_STATE_HOME/kamimusubi/app-history.json` (default `~/.local/state/kamimusubi/app-history.json`).

Each launch multiplies previous scores by 0.99, adds one to the chosen entry and keeps the top 100. The resident shell and the launcher apply new events to the latest history under a lock. An open launcher reloads changes automatically.

## CLI & IPC

Running `kamimusubi` without arguments is equivalent to `kamimusubi run`. Use `kamimusubi --help` for the command list. In zsh, run `compinit` as usual. Completion uses local IPC definitions and works while the shell is offline. Unknown IPC targets and arguments pass through to Quickshell.

```bash
kamimusubi path
kamimusubi status
kamimusubi lock
kamimusubi restart
kamimusubi reload
kamimusubi dev [DIR]
kamimusubi prod
kamimusubi init-config

# IPC calls (automatically target active prod or dev instance)
kamimusubi ipc panel toggle launcher
kamimusubi ipc panel toggle clipboard
kamimusubi ipc panel toggle wallpaper
kamimusubi ipc panel toggle control-center
kamimusubi ipc panel toggle notifications
kamimusubi ipc caffeine toggle
kamimusubi ipc shell reload
```
