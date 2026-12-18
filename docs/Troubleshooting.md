# Troubleshooting

[Home](../README.md) · [Configuration](Configuration.md) · [Commands](Commands.md) · [Development](Development.md)

## The sidebar is missing

Run the following in your Hyprland session.

```bash
kamimusubi status
kamimusubi path
journalctl --user -b -u kamimusubi.service
```

If the path points to a missing development checkout, run `kamimusubi prod` to return to the packaged shell. If the service is already running, use `kamimusubi restart` to restart that instance.

Mikahayahi's `--packages-only` skips desktop setup. Use the [full installation](../README.md#installation) to set up the session. For problems before Hyprland starts, see [Mikahayahi troubleshooting](https://github.com/ry2x/Mikahayahi/blob/main/docs/Troubleshooting.md).

## Changes do not appear

Check the active file in **Control Center → Settings**. If you use `KAMIMUSUBI_CONFIG`, confirm that the CLI and user service see the same path. The shell keeps the last valid settings when JSON is incomplete or invalid. Correct the file and save it again. Use `kamimusubi reload` to request a fresh read of the configuration and theme.

If Notification Settings or the wallpaper selector cannot save an edit, check that your account can write to the file and its directory. Resolve the error and choose **Retry** in the same view.

## Wallpaper controls are unavailable

If folder selection is disabled, check whether `MIKAHAYAHI_WALLPAPER_DIR` is set in the session. For missing Drawing transitions, check for both [Drawing packages](Development.md#desktop-dependencies). Run `mikahayahi theme bake-drawing` after selecting the folder.

If the **Add** action, video items or Wallpaper Engine projects do not appear, check that `mikahayahi-cli` 0.3.0 or later is installed (`mikahayahi wallpaper --help`). Video and Wallpaper Engine playback and thumbnail capture require `skwd-paper-bin` (`skwd-paper-v2` with `capture-scenes`) and `libvips`. If Steam Workshop fetch or update reports a missing or expired Steam session, sign in interactively in a terminal with `steamcmd +login <username> +quit` and retry in the selector.

## Wi-Fi or Bluetooth is unavailable

```bash
systemctl is-active NetworkManager.service bluetooth.service
nmcli device status
bluetoothctl list
rfkill list
```

- **Service unavailable** means the shell cannot use the corresponding backend. Another manager can provide internet access while Kamimusubi's Wi-Fi controls require NetworkManager. Check [Mikahayahi's service decisions](https://github.com/ry2x/Mikahayahi/blob/main/docs/Installation.md#network-and-bluetooth) before changing an active connection.
- **No adapter** means the service is present but the shell has no corresponding device. Check hardware detection and the selected adapter.
- **Blocked** means the device cannot be enabled from the normal power toggle. Check the rfkill output and hardware switch.
- **Unmanaged adapter** means NetworkManager does not manage that Wi-Fi interface.

If a Bluetooth passkey prompt is missing, inspect `systemctl --user status blueman-applet.service` in Hyprland. Blueman supplies the pairing agent.

## The lock request is unconfirmed

Run `kamimusubi ipc lock status`. A response of `starting` or a CLI exit code of `2` does not confirm a lock. Avoid launching a second locker. See [lock confirmation](Commands.md#lock-confirmation) for the status values and fallback behavior.

Mikahayahi routes the [lock shortcut](https://github.com/ry2x/Mikahayahi/blob/main/docs/Desktop.md#shortcuts) and idle locking through `mikahayahi lock`. When investigating custom bindings, check both the Hyprland power keybindings and the hypridle lock command.
