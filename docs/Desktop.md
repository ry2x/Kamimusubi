# Desktop

[Home](../README.md) · [Configuration](Configuration.md) · [Commands](Commands.md) · [Troubleshooting](Troubleshooting.md)

## Mikahayahi shortcuts

| Shortcut | Open | What to try |
| --- | --- | --- |
| Super + R | Application launcher | Search with several terms or use the Google fallback |
| Super + Shift + N | Control Center | Change Wi-Fi, Bluetooth, power, volume and display settings |
| Super + N | Notification Center | Review alerts, set Do Not Disturb or check world clocks |
| Super + V | Clipboard history | Filter by type and preview text or images |
| Super + Semicolon | Emoji picker | Search in English or Japanese |
| Super + Q | Wallpaper selector | Search images, choose a folder or preview transition options |
| Super + L | Lock screen | Lock the current session |

The [Mikahayahi keybindings](https://github.com/ry2x/Mikahayahi/tree/main/base/.config/hypr/modules/keybinds) define these shortcuts. You can also [open panels over IPC](Commands.md#panels).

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

The launcher supports IME composition and ranks apps using [launch history](Commands.md#launcher-history). Its diagonal wallpaper artwork comes from Mikahayahi's ImageMagick theme hook.

Clipboard history uses `cliphist` and `wl-copy`. It shows WebP thumbnails with full-size previews and asks for confirmation before clearing the history.

The emoji picker groups recent entries and nine Unicode categories in a ten-column grid. Use the arrow keys to navigate, Tab to change focus, Enter to select and Esc to close. Preview the glyph, name, Unicode and search keywords before copying. Recent selections are saved in `~/.local/state/kamimusubi/emoji-recent.json` by default.

## Wallpapers

Browse the cover flow, search the thumbnail cache and select a transition and duration. The selector detects mixed monitor layouts. Drawing and Drawing (Rainbow) require the optional Drawing packages in Mikahayahi's installer. Run `mikahayahi theme bake-drawing` to prepare their caches. See [wallpaper settings](Configuration.md#wallpapers-and-themes) for folder and transition precedence.

## Lock screen and power

The lock screen shows time, date, weather and a notification count. Sender names, message text, images and actions stay hidden. Non-transient notifications received while locked remain available after unlocking.

The selected media player appears with a 40-band CAVA spectrum, volume and microphone controls. If that player disappears, the shell prefers a playing source, then the first available source. When idle, the lock screen displays your [configured quote](Configuration.md#settings-reference).

The Power menu checks the locker, Hyprland and systemd-logind. Disabled actions show the reason. Actions requiring authorization remain selectable. Log out, restart and shutdown require confirmation. Failed requests appear in the on-screen display.

## Remote display

Mikahayahi's Sunshine controller activates the virtual output `RMT-1` for streaming and informs Kamimusubi over IPC. Use `mikahayahi remote status` to check the controller and `kamimusubi ipc remote status` to check the shell's view of the session.
