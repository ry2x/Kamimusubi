# Desktop

[Home](../README.md) · [Configuration](Configuration.md) · [Commands](Commands.md) · [Troubleshooting](Troubleshooting.md)

Open panels with [Mikahayahi’s Hyprland shortcuts](https://github.com/ry2x/Mikahayahi/blob/main/docs/Desktop.md#shortcuts) or [IPC commands](Commands.md#panels).

## Sidebar and Control Center

Each monitor has a 44 px sidebar. Its layout changes between Regular, Compact and Minimal as screen height changes. The bar shows workspace activity, weather, time, Wi-Fi, Fcitx5, the system tray, resource usage, volume and battery status. Left-click the update counter for details or right-click to start the updater.

Control Center groups the most common controls on its home page. Open the corresponding subpage for more detail.

- **Audio and media** show PipeWire levels, microphone input and a live spectrum. Select a player to share it with the lock screen.
- **Display and brightness** lets you adjust individual monitors. Volume, brightness and mute changes appear at the top of the screen.
- **Power and Caffeine** let you choose a power profile and cycle Caffeine through Active, Remote and Inactive. The mode survives shell restarts within the session.
- **Resources, updates and battery** show CPU and GPU temperatures, memory, VRAM, storage, top processes, available packages and battery details.
- **Capture** uses `hyprcrop` for screenshots and `wf-recorder` for recording. See [recording settings](Configuration.md#settings-reference) for the output path and audio source.

## Wi-Fi and Bluetooth

Choose an adapter at the top of the page when several are available. Wi-Fi power affects all radios managed by NetworkManager. Bluetooth power, scanning and device lists follow the selected adapter.

Kamimusubi tries saved Wi-Fi credentials first and asks for a personal network password only when needed. Open advanced settings for new enterprise connections. Blueman handles Bluetooth passkey confirmation. Closing a page stops its own scans and clears the Wi-Fi password form.

## Notifications

Hover over a banner to pause its timer. Notification Center groups alerts by application and lets you undo **Clear All** for five seconds. Use notification settings to mute individual applications or set a Do Not Disturb timer. The adjacent calendar shows local time, weather and [world clocks](Configuration.md#settings-reference).

With **Play sounds** enabled, Kamimusubi uses `canberra-gtk-play` for a sender's local `sound-file` (absolute path) or themed `sound-name`. A missing sound hint, the sender's `suppress-sound` flag or a muted app keeps the alert silent. During Do Not Disturb, only critical sounds are eligible when **Allow critical alerts in DND** is enabled.

Sounds are independent of banners. New alerts can appear while a sound plays without overlapping audio. Reloading the shell does not replay old alerts.

## Launcher, clipboard and emoji

The launcher supports multi-word searches, IME composition and a Google search fallback. It ranks apps using [launch history](Commands.md#launcher-history). Its diagonal wallpaper artwork comes from Mikahayahi's ImageMagick theme hook.

Clipboard history uses `cliphist` and `wl-copy`. Filter entries by type and preview text or images. The panel shows WebP thumbnails with full-size previews and asks for confirmation before clearing the history.

Search for emoji in English or Japanese. The picker groups recent entries and nine Unicode categories in a ten-column grid. Use the arrow keys to navigate, Tab to change focus, Enter to select and Esc to close. Preview the glyph, name, Unicode and search keywords before copying. Recent selections are saved in `~/.local/state/kamimusubi/emoji-recent.json` by default.

## Wallpapers

Browse the cover flow, search by name, folder, media type or Workshop ID, and select a transition and duration. The selector detects mixed monitor layouts (excluding the virtual remote output). Drawing and Drawing (Rainbow) require the optional Drawing packages in Mikahayahi's installer. Run `mikahayahi theme bake-drawing` to prepare their caches. See [wallpaper settings](Configuration.md#wallpapers-and-themes) for folder and transition precedence.

With `mikahayahi-cli` 0.3.0 or later (`mikahayahi wallpaper`), the selector manages static images, videos, local Wallpaper Engine `scene`/`video` projects and downloaded Steam Workshop items together:

- The initial list loads before conversion. Thumbnails and preview posters are generated on demand for the selected and nearby cards via `mikahayahi wallpaper thumbs --stdin --jsonl`.
- Use **Add** (or the empty-state action) to copy a local image or video, link a large file or Wallpaper Engine project directory (`--link`), or fetch a Workshop item by URL or numeric ID. Workshop fetch and **Update** accept an optional Steam username (defaulting to `MIKAHAYAHI_STEAM_USER`) and use your cached `steamcmd` login without asking for passwords or Steam Guard codes.
- Adding, linking, fetching or updating highlights the item without changing the active wallpaper until you apply it. The selector and launcher always use still posters or thumbnails for Qt image rendering and never pass a video or project directory directly.
- When `mikahayahi` is older than 0.3.0 or unavailable, the selector falls back to the static-image scanner and legacy apply/status path.

## Lock screen and power

The lock screen shows time, date, weather and a notification count. Sender names, message text, images and actions stay hidden. Non-transient notifications received while locked remain available after unlocking.

The selected media player appears with a 40-band CAVA spectrum, volume and microphone controls. If that player disappears, the shell prefers a playing source, then the first available source. When idle, the lock screen displays your [configured quote](Configuration.md#settings-reference).

The Power menu checks the locker, Hyprland and systemd-logind. Disabled actions show the reason. Actions requiring authorization remain selectable. Log out, restart and shutdown require confirmation. Failed requests appear in the on-screen display.

## Remote display

Mikahayahi's Sunshine controller activates the virtual output `RMT-1` for streaming and informs Kamimusubi over IPC. Use `mikahayahi remote status` to check the controller and `kamimusubi ipc remote status` to check the shell's view of the session.
