# Kamimusubi

A Wayland desktop shell built with [Quickshell](https://quickshell.org/) (Qt 6 / QML, Vulkan RHI) for Arch Linux and Hyprland, paired with [Mikahayahi](https://github.com/ry2x/Mikahayahi).

## Features

- **Left Sidebar (`44px`)**: Per-monitor bar with 3-tier height density (`Regular` / `Compact` / `Minimal`), workspace dots, horizontal scroll indicator, weather & clock pill, system updates counter (left-click details / right-click updater + auto-reload), Wi-Fi, Fcitx5 / System Tray popover, CPU/RAM/GPU glance, volume, and optional battery.
- **Control Center**: Quick toggles (Wi-Fi, Bluetooth, Power Profile, 3-mode Caffeine persisted across shell restarts in tmpfs), real-time PipeWire FFT audio spectrum media card, volume & all-monitor brightness sliders, screenshot (`hyprcrop`) / screen recording (`wf-recorder`), plus 11 subpages (`Wi-Fi`, `Bluetooth`, `Power Mode`, `Audio`, `Display & Brightness`, `Media`, `Resources` with CPU/GPU temps, VRAM, storage & top processes, `System Updates`, `Battery`, `Power`, `Settings`).
- **Notification Center & Banners**: Slide-in desktop alert stack with hover-paused timers, same-app notification stacking inside the center, DND duration timers, 5-second Undo Clear All, persistent per-app mute & notification preferences, plus left context column (Local time, Calendar, Weather, IANA World clocks).
- **Process-Isolated Modals**: Heavy overlays run as standalone one-shot `qs` processes that exit immediately on close, returning GPU/RAM allocations back to the OS:
  - **Application Launcher** (`modal-launcher.qml`): ImageMagick diagonal-cut wallpaper artwork, frecency history with per-launch aging (`0.99`), multi-keyword search, Google fallback row, and IME preedit handling.
  - **Clipboard History** (`modal-clipboard.qml`): `cliphist` + `wl-copy` integration, `vipsthumbnail` WebP list thumbnails, full text & image preview, type filters, verified deletion/clear recovery flows, and confirmation modal.
  - **Wallpaper Selector** (`modal-wallpaper.qml`): Animated 3D coverflow selector with pre-cached WebP thumbnails, mixed-monitor detection, search, and folder picker.
- **Live Matugen Theme & Config**: Watches `~/.cache/kamimusubi/theme.json` and `~/.config/kamimusubi/config.json` via `FileView` for instant live updates.
- **On-Demand Remote Display**: Virtual `RMT-1` output stays dormant locally and activates only via `remote enter` / `remote release` IPC.

## Requirements

- Arch Linux / Hyprland
- `quickshell` (Qt 6.12+ with Vulkan RHI)
- `matugen`, `skwd-paper-bin` (or `awww` fallback), `imagemagick`, `libvips` (`vipsthumbnail`), `python` (wallpaper scanning)
- Optional: `skwd-deck-bin` + `skwd-drawing-model` (enables the opt-in `Drawing` / `Drawing (Rainbow)` wallpaper transitions; pre-generate caches with `mikahayahi theme bake-drawing`)
- `cliphist`, `wl-clipboard`, `hyprcrop`, `wf-recorder`, `slurp`, `zenity`
- `pipewire`, `wireplumber`, `libpulse` (`parec`/`pactl`), `python-numpy` (or `cava`)
- `ddcutil` and/or `brightnessctl`
- `pacman-contrib` (`checkupdates`), `paru` (optional AUR updates)

## Configuration

Copy the template to `~/.config/kamimusubi/config.json` (automatically managed if using [Mikahayahi](https://github.com/ry2x/Mikahayahi)):

```bash
mkdir -p ~/.config/kamimusubi
cp config.json.template ~/.config/kamimusubi/config.json
```

All fields are optional and hot-reloaded on save:

- `brightness.backend`: `"auto"` | `"ddcutil"` | `"brightnessctl"`
- `battery.show`: `"auto"` | `true` | `false`
- `weather.location`: Location name for `wttr.in` (empty for IP auto-detect)
- `notifications`: `maxCount`, `showBanners`, `playSounds`, `allowCriticalInDnd`, `showWhenLocked`, `mutedApps` (synced bidirectionally with the Notification Settings UI)
- `externalApps`: `audioControl`, `bluetoothSettings`, `wifiSettings`, `updateManager`, `systemMonitor`, `configEditor`, `gtkSettings`, `qtSettings`
- `worldClocks`: List of `{ "label": "...", "tz": "Area/City" }` IANA timezones
- `recorder`: `savePath`, `filenameFormat`, `recordAudio`, `audioSource` (`"system"` | `"mic"`)
- `profile`: `avatarPath`, `handle`, `os`
- `wallpaper.directory`: Root wallpaper directory
- `remote.outputName`: Virtual output name (default `"RMT-1"`)

## Running

```bash
# Run directly from the repository root
QSG_RHI_BACKEND=vulkan MALLOC_CONF=narenas:2,dirty_decay_ms:1000,muzzy_decay_ms:1000 qs -p .
```

Or enable the `systemd --user` service provided by [Mikahayahi](https://github.com/ry2x/Mikahayahi):

```bash
systemctl --user enable --now kamimusubi.service
```

## IPC

```bash
qs ipc -p ~/Profile/Kamimusubi call panel toggle launcher
qs ipc -p ~/Profile/Kamimusubi call panel toggle clipboard
qs ipc -p ~/Profile/Kamimusubi call panel toggle wallpaper
qs ipc -p ~/Profile/Kamimusubi call panel toggle control-center
qs ipc -p ~/Profile/Kamimusubi call panel toggle notifications
qs ipc -p ~/Profile/Kamimusubi call caffeine toggle
qs ipc -p ~/Profile/Kamimusubi call shell reload
```
