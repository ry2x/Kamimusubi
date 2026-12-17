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

To test CLI changes before installation, use `packaging/kamimusubi/src/kamimusubi` after building. Its `run` command passes the binary path to QML in `KAMIMUSUBI_CLI`, so the lock and power menu use the same build. Run only one resident shell per session.
