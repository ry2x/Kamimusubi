# Commands and IPC

[Home](../README.md) · [Desktop](Desktop.md) · [Development](Development.md) · [Troubleshooting](Troubleshooting.md)

## Shell commands

Use `kamimusubi --help` to list commands. Running `kamimusubi` without arguments starts the shell, just like `kamimusubi run`. In a Mikahayahi session, systemd already runs the shell. Use the commands below to control that instance.

| Command                  | Effect                                                              |
| ------------------------ | ------------------------------------------------------------------- |
| `kamimusubi status`      | Show the configured mode, active shell directory and service status |
| `kamimusubi path`        | Print the active shell directory                                    |
| `kamimusubi reload`      | Reload the configuration and theme over IPC                         |
| `kamimusubi restart`     | Restart the user service                                            |
| `kamimusubi init-config` | Create personal settings if missing                                 |
| `kamimusubi lock`        | Request a session lock with a hyprlock fallback                     |
| `kamimusubi dev [DIR]`   | Switch to a local checkout, defaulting to the current directory     |
| `kamimusubi prod`        | Return to the packaged QML shell                                    |

In zsh, `compinit` loads the packaged completion script. Suggestions use local IPC definitions and work while Kamimusubi is offline. Unknown targets and arguments pass through to Quickshell.

## Panels

Use `kamimusubi ipc TARGET FUNCTION [ARGS...]` to call the active shell. The following examples open or close individual panels.

```bash
kamimusubi ipc panel toggle launcher
kamimusubi ipc panel toggle clipboard
kamimusubi ipc panel toggle emoji
kamimusubi ipc panel toggle wallpaper
kamimusubi ipc panel toggle control-center
kamimusubi ipc panel toggle notifications
```

Other panel names include `power` and `tray`. Use `kamimusubi ipc panel close` to dismiss the current panel.

## IPC reference

Each row lists functions for one target. For example, `kamimusubi ipc caffeine toggle` cycles the Caffeine mode. `kamimusubi ipc shell status` returns JSON describing the active panel, notifications, recording, lock and remote state.

| Target       | Functions                                       |
| ------------ | ----------------------------------------------- |
| `shell`      | `status`, `reload`                              |
| `panel`      | `toggle NAME`, `close`                          |
| `launcher`   | `record DESKTOP_ID`                             |
| `lock`       | `lock`, `status`                                |
| `audio`      | `up`, `down`, `mute`, `micMute`                 |
| `brightness` | `up`, `down`, `refresh`, `dim`, `restore`       |
| `caffeine`   | `toggle`, `status`                              |
| `wallpaper`  | `pause`, `resume`, `random`, `status`           |
| `record`     | `toggle`, `toggleSilent`, `toggleAudio`, `stop` |
| `updates`    | `launch`, `refresh`, `status`                   |
| `remote`     | `enter`, `release`, `status`                    |

The Sunshine controller sends `remote enter` and `remote release` to update the shell's view of the remote session. Use `mikahayahi remote` subcommands to manage the controller itself.

## Lock confirmation

The Power menu, `kamimusubi ipc lock lock` and `kamimusubi lock` share a launcher. The IPC request returns `starting` when accepted. Poll `kamimusubi ipc lock status` to distinguish the following states.

| State      | Meaning                                        |
| ---------- | ---------------------------------------------- |
| `starting` | A lock request is in progress                  |
| `locked`   | The compositor confirmed the session lock      |
| `fallback` | hyprlock is running without a readiness signal |
| `failed`   | Lock startup failed                            |
| `timeout`  | Confirmation timed out                         |
| `unlocked` | The session is unlocked                        |

The CLI waits up to two seconds for confirmation. Exit code `2` means that the request is unconfirmed. **Do not start a second locker.** Query the status instead. On startup failure the launcher attempts hyprlock once under the same guard. Its owner waits for hyprlock to exit. Exit code `1` indicates failure.

## Launcher history

External launchers can report a desktop ID once per launch with `kamimusubi ipc launcher record kitty.desktop`. This updates the score without starting the app. The final `.desktop` is optional.

Each event multiplies previous scores by 0.99, adds one to the selected entry and retains the top 100. The resident shell and launcher update the latest history under a lock. An open launcher picks up changes automatically. History lives in `$XDG_STATE_HOME/kamimusubi/app-history.json`, normally `~/.local/state/kamimusubi/app-history.json`.
