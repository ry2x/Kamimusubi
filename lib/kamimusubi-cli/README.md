# Kamimusubi CLI

Go and Cobra CLI for the Kamimusubi shell, IPC, service management and session locking. The Arch package includes the QML shell and zsh completion.

## Rebuild the installed CLI

For desktop setup, use [Mikahayahi](https://github.com/ry2x/Mikahayahi#installation). To update an existing installation after changing the Go code, run these commands from the Kamimusubi repository root.

```bash
(cd packaging/kamimusubi && makepkg -sif)
systemctl --user daemon-reload
kamimusubi restart
```

Use `kamimusubi --help` to list commands. Running `kamimusubi` without arguments starts the shell. Use `kamimusubi dev "$PWD"` to switch the service to this checkout and `kamimusubi prod` to return to the packaged shell.

## Development Checks

```bash
(cd lib/kamimusubi-cli && go test ./... && go vet ./...)
python -B -m unittest discover -s tests
(cd packaging/kamimusubi && makepkg -f)
```

To test CLI changes before installation, use `packaging/kamimusubi/src/kamimusubi` after building. Its `run` command passes the binary path to QML in `KAMIMUSUBI_CLI`, so the shell and its modals use the same build for internal commands. Run only one resident shell per session.

## Internal commands

QML uses `Config.cli` to run these hidden commands. Pass `--` before positional arguments so an ID or path beginning with a dash stays literal. Rebuild the CLI when changing the interface, including in development mode.

| Command | Behavior |
| --- | --- |
| `__launch -- COMMAND [ARG...]` | Run an external application in a new user scope, preserving arguments and exit status |
| `__config-patch -- PATH JSON` | Merge a batch of section updates into the latest configuration |
| `__app-history -- PATH ID...` | Record normalized app IDs in launch order |
| `__emoji-recent -- PATH EMOJI...` | Record copied emojis in copy order |
| `__mic-level -- DEVICE` | Stream one input level from 0 to 100 per line until stopped |
| `__wallpaper-scan -- DIR CACHE` | List static images as JSON pairs, then emit an updated list if thumbnails were generated |

The static scanner runs only when Mikahayahi lacks the wallpaper commands. With Mikahayahi 0.3.0 or later, the shell uses `mikahayahi wallpaper` for the library and thumbnails.
