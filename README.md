# Kamimusubi

Quickshell-based desktop shell for Arch Linux / Hyprland (`QSG_RHI_BACKEND=vulkan`), designed from the Penpot `Kamimusubi` specification and paired with [Mikahayahi](../Mikahayahi).

## Architecture

- **Resident Shell (`shell.qml`)**: Per-monitor left sidebar (`44px`, `radius 16`, 3-tier height density), System Tray & Fcitx5 popover, Control Center (with 11 subpages and PipeWire FFT audio spectrum), Notification Center (with same-app stacking, DND durations, calendar, weather, and IANA world clocks), Banners, and OSD.
- **Process-Isolated Modals (`modal-launcher.qml`, `modal-clipboard.qml`, `modal-wallpaper.qml`)**: Heavy image/icon overlays run in dedicated one-shot `qs` processes that exit via `Qt.quit()` on close, returning Vulkan/RAM allocations immediately to the OS.
- **Background Materials (Dark)**: Outer panels at `68%` opacity with Hyprland `24px` blur, inner cards at `42%` (no double blur), standalone banners/OSD at `81.44%`, confirm dialogs at `82%`, launcher search over artwork at `92%`.
- **Live Matugen Theme & User Config**: Watches `~/.cache/kamimusubi/theme.json` and `~/.config/kamimusubi/config.json` (see `config.json.template`) via `FileView` for live reloads.
- **Session Persistence**: App launcher frecency (`~/.local/state/kamimusubi/app-history.json`) and reboot-resetting Caffeine state (`$XDG_RUNTIME_DIR/kamimusubi/caffeine-mode`).
- **On-Demand Remote Output**: Virtual `RMT-1` stays dormant locally and spawns only when `mikahayahi ipc remote enter` is invoked (closed on `remote release`).

## Running Locally

```bash
QSG_RHI_BACKEND=vulkan qs -p /home/haku/Profile/Kamimusubi
```
