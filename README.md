# Kamimusubi

Kamimusubi is the [Quickshell](https://quickshell.org/) desktop shell for [Mikahayahi](https://github.com/ry2x/Mikahayahi) on Arch Linux and Hyprland. It brings together a per-monitor sidebar, Control Center, notifications, an application launcher and a session lock screen. The wallpaper sets the colors across the shell.

## Installation

### Quick install

Install Kamimusubi through Mikahayahi. Standalone installation is unsupported. On Arch Linux x86_64, run the following as your login user with sudo access. Keep the checkout in place for the linked dotfiles.

> [!IMPORTANT]
> Mikahayahi uses CachyOS repositories and can enable TTY1 autologin for zsh accounts. Review the [installation guide](https://github.com/ry2x/Mikahayahi/blob/main/docs/Installation.md) before proceeding.

```bash
sudo pacman -S --needed git
git clone https://github.com/ry2x/Mikahayahi.git ~/dotfiles/Mikahayahi
cd ~/dotfiles/Mikahayahi
./install.sh
```

### `--dry-run`

To preview package choices, services and potential file conflicts, replace the last command above with the following. The preview runs without sudo, downloads or system changes.

```bash
./install.sh --dry-run
```

## First session

Check [Mikahayahi's display settings](https://github.com/ry2x/Mikahayahi/blob/main/docs/Desktop.md#before-starting-hyprland) before starting Hyprland. The installer enables Kamimusubi for the next session. Use [Mikahayahi’s keyboard shortcuts](https://github.com/ry2x/Mikahayahi/blob/main/docs/Desktop.md#shortcuts) to open the launcher, Control Center and wallpaper selector.

Open **Control Center → Settings** to find your configuration file. Its default location is `~/.config/kamimusubi/config.json`.

## Documentation

| Guide                                           | What you can do                                                            |
| ----------------------------------------------- | -------------------------------------------------------------------------- |
| [Desktop](docs/Desktop.md)                      | Explore the sidebar, manage devices, control media and use the lock screen |
| [Configuration](docs/Configuration.md)          | Set up weather, notifications, wallpapers and external apps                |
| [Commands](docs/Commands.md)                    | Control panels, check lock status and script the shell over IPC            |
| [Troubleshooting](docs/Troubleshooting.md)      | Diagnose startup, configuration and connectivity problems                  |
| [Development](docs/Development.md)              | Switch between packaged and local QML, rebuild the package and run checks  |
| [CLI development](lib/kamimusubi-cli/README.md) | Build and test the Go CLI                                                  |
