# Configuration

[Home](../README.md) · [Desktop](Desktop.md) · [Troubleshooting](Troubleshooting.md)

## Edit your settings

Open **Control Center → Settings** to see the active path. Mikahayahi creates your personal configuration outside the checkout. If the file is missing, run `kamimusubi init-config` to create it from the [packaged template](https://github.com/ry2x/Kamimusubi/blob/main/config.json.template).

The CLI and shell look for the file in this order. Give the CLI and the systemd user service the same environment.

1. `$KAMIMUSUBI_CONFIG` when set
2. `$XDG_CONFIG_HOME/kamimusubi/config.json` when `XDG_CONFIG_HOME` is set
3. `~/.config/kamimusubi/config.json`

All keys are optional. Merge the fields you want into the existing JSON object. For example, these settings show Kyoto weather and rotate wallpapers every 30 minutes.

```json
{
    "weather": { "location": "Kyoto" },
    "wallpaper": {
        "directory": "~/Pictures/Wallpapers",
        "autoRandom": true,
        "intervalMinutes": 30
    }
}
```

Kamimusubi watches the file and applies valid edits as you save. Removing a key restores its default. Invalid or incomplete JSON leaves the last valid settings in effect.

## Settings reference

| Key                             | Values and behavior                                                                                                                                                    |
| ------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `brightness.backend`            | `"auto"`, `"ddcutil"` for external displays or `"brightnessctl"` for backlights                                                                                        |
| `battery.show`                  | `"auto"`, `true` or `false`                                                                                                                                            |
| `weather.location`              | Location for wttr.in. The template uses Tokyo. An empty string allows IP-based detection. `KAMIMUSUBI_WEATHER_LOCATION` takes precedence when set to a nonempty value. |
| `worldClocks`                   | Up to eight entries with a `label` and an IANA `tz`, such as `{"label":"London","tz":"Europe/London"}`                                                                 |
| `notifications`                 | `maxCount` (1–200), `showBanners`, `playSounds`, `allowCriticalInDnd` and `mutedApps`. Notification Settings also writes these values.                                 |
| `externalApps`                  | Commands for `audioControl`, `bluetoothSettings`, `wifiSettings`, `updateManager`, `systemMonitor`, `configEditor`, `gtkSettings` and `qtSettings`                     |
| `recorder`                      | `savePath`, `filenameFormat`, `recordAudio` and `audioSource` (`"system"` or `"mic"`)                                                                                  |
| `profile`                       | `avatarPath` (default `~/.face`), `handle` and `os`                                                                                                                    |
| `wallpaper`                     | `directory`, `autoRandom`, `intervalMinutes`, `transition` and `transitionDurationMs`                                                                                  |
| `lock`                          | `quoteIcon` (Nerd Font glyph), `quoteTitle` and `quoteSubtitle` appear when media is idle                                                                              |
| `lock.liveWallpaper`            | Defaults to `true`. Set to `false` to use the still wallpaper on the lock screen and stop its extra renderer.                                                          |
| `lock.liveWallpaperIdleSeconds` | Seconds without input before pausing motion on all lock screens. Defaults to `30`. Use `0` for continuous playback.                                                    |
| `remote.outputName`             | Virtual monitor name. Keep it aligned with Mikahayahi's remote display, normally `RMT-1`.                                                                              |

## Wallpapers and themes

The lock screen plays the current skwd video or Wallpaper Engine scene for each monitor, muted at up to 30 fps. Playback starts independently when the session locks. It uses extra GPU resources and leaves desktop playback unchanged. The still image remains visible while loading or if playback is unavailable. To turn motion off, add `"liveWallpaper": false` inside the existing `lock` object. Changes also apply while locked.

After 30 seconds without input, the lock screen holds the last frame and keeps the renderer in memory. Keyboard or pointer activity resumes playback on all monitors. This timer starts when the session locks and works independently of hypridle, Caffeine and the password prompt timeout.

The wallpaper selector, `mikahayahi wallpaper` and `mikahayahi theme random` share the same folder priority. The environment variable `MIKAHAYAHI_WALLPAPER_DIR` overrides `wallpaper.directory`, which defaults to `~/Pictures/Wallpapers`. With the override active, the folder picker is disabled and other edits preserve the configured directory. Steam Workshop items fetched with `mikahayahi-cli` 0.3.0+ stay in `$XDG_DATA_HOME/mikahayahi/wallpapers/workshop` independently of the local folder. Set `MIKAHAYAHI_STEAM_USER` to your Steam login name (username only) to supply a default account for Workshop downloads and updates without retyping it in the selector.

Enable `autoRandom` to rotate images every `intervalMinutes` (1–1440 minutes). The default transition is `"random"`. Set `transitionDurationMs` to `0` for the preset duration or specify up to 20000 milliseconds.

Interactive transition changes override the saved settings for the current runtime session. Kamimusubi stores them in `$XDG_RUNTIME_DIR/kamimusubi/wallpaper-transition.json`. The shell watches Matugen's generated palette at `$XDG_CACHE_HOME/kamimusubi/theme.json`, normally `~/.cache/kamimusubi/theme.json`.

## Shared session state

Control Center and the lock screen share the selected MPRIS service name in `$XDG_RUNTIME_DIR/kamimusubi/media-player`. The file contains no track metadata. The Caffeine mode is stored alongside it in `caffeine-mode`. Both survive shell restarts within the session.
