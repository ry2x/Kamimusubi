"""Public CLI behavior and the QML power protocol, with isolated commands."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest

from cli_bin import CLI, MOCK_CLI


class CliTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.shell = self.home / "local shell"
        self.shell.mkdir()
        (self.shell / "shell.qml").touch()
        self.runtime = self.home / "kamimusubi"
        self.env = dict(HOME=tmp.name, PATH=tmp.name, XDG_RUNTIME_DIR=tmp.name,
                        KAMIMUSUBI_DIR=str(self.shell))
        self.log = self.home / "calls"

    def stub(self, name, body):
        exe = self.home / name
        exe.write_text("#!/bin/bash\n" + body + "\n")
        exe.chmod(0o755)

    def invoke(self, *args, code=0, binary=CLI, **env):
        result = subprocess.run([binary, *args], cwd=self.home, env=self.env | env,
                                capture_output=True, text=True, timeout=5)
        self.assertEqual(result.returncode, code, (args, result.stdout, result.stderr))
        return result.stdout

    def test_launch_scopes_literal_argv_and_never_retries_on_exit(self):
        self.stub("systemctl", '[[ $1 == --user && $2 == show ]]')
        self.stub("systemd-run", """
printf '%s\\n' "$@"
while [[ $1 != -- ]]; do shift || exit 2; done
shift
exec "$@"
""")
        self.stub("app", "echo started >> calls; exit 1")
        argv = ["app", "--help", "two words", "$HOME", "$1", ";", "", "--"]
        result = self.invoke("__launch", "--", *argv, code=1)
        self.assertEqual(result.splitlines(), [
            "--user", "--scope", "--quiet", "--collect", "--expand-environment=no", "--", *argv,
        ])
        self.assertEqual(self.log.read_text().splitlines(), ["started"])

    def test_launch_without_runner_or_user_manager(self):
        self.stub("app", """printf '%s\\n' "$@"; exit 7""")
        self.stub("systemctl", "exit 0")
        args = ["__launch", "--", "app", "--literal", "a b"]
        self.assertEqual(self.invoke(*args, code=7), "--literal\na b\n")
        self.stub("systemd-run", "exit 2")
        self.stub("systemctl", "exit 1")
        self.assertEqual(self.invoke(*args, code=7), "--literal\na b\n")
        self.invoke("__launch", "--", code=1)

    def test_run_records_path_and_executes_qs(self):
        self.stub("mock-qs", """printf '%s\\n' "$@" "$KAMIMUSUBI_DIR" "$KAMIMUSUBI_CLI" "$QSG_RHI_BACKEND" "$QSG_RENDER_LOOP" "$MALLOC_CONF"
exit 7""")
        result = self.invoke(binary=MOCK_CLI, code=7)
        self.assertEqual(result.splitlines(), ["-p", str(self.shell), str(self.shell), str(MOCK_CLI),
                                              "vulkan", "basic", "narenas:2,dirty_decay_ms:1000,muzzy_decay_ms:1000"])
        (self.home / "shell.qml").touch()
        link = self.home / "link"
        link.symlink_to(self.home)
        result = self.invoke("run", link, binary=MOCK_CLI, code=7, QSG_RHI_BACKEND="custom", QSG_RENDER_LOOP="threaded", MALLOC_CONF="user")
        self.assertEqual(result.splitlines(), ["-p", str(self.home), str(self.home), str(MOCK_CLI), "custom", "threaded", "user"])
        self.invoke("run", "absent", binary=MOCK_CLI, code=1)
        self.assertEqual((self.runtime / "shell-dir").read_text(), str(self.home) + "\n")
        self.assertEqual(self.invoke("path").strip(), str(self.home))

    @unittest.skipUnless(shutil.which("qs") and shutil.which("dbus-run-session"), "requires qs and dbus")
    def test_offscreen_run_and_ipc(self):
        (self.shell / "shell.qml").write_text("""
import Quickshell
import Quickshell.Io

ShellRoot {
    IpcHandler {
        target: "probe"
        function cli(): string { return Quickshell.env("KAMIMUSUBI_CLI"); }
    }
}
""")
        result = subprocess.run(["dbus-run-session", "--", "bash", "-c", """
set -eu
"$CLI" run >log 2>&1 &
child=$!
trap 'kill "$child" 2>/dev/null || true; wait "$child" || true' EXIT
for i in {1..50}; do
    if [[ $("$CLI" ipc probe cli 2>/dev/null) == "$CLI" ]]; then exit 0; fi
    sleep 0.05
done
cat log
exit 1
"""], cwd=self.home, env=self.env | dict(CLI=str(CLI), PATH=os.defpath, QT_QPA_PLATFORM="offscreen",
                                         QSG_RHI_BACKEND="software", LANG="C.UTF-8"),
                                capture_output=True, text=True, timeout=8)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_ipc_passthrough_and_reload(self):
        self.stub("mock-qs", """printf '%s\\n' "$@"; exit 9""")
        prefix = ["ipc", "-p", str(self.shell), "call"]
        args = ["future", "action", "--help", "--", "two words", "$HOME", ""]
        self.assertEqual(self.invoke("ipc", *args, binary=MOCK_CLI, code=9).splitlines(), prefix + args)
        self.assertEqual(self.invoke("reload", binary=MOCK_CLI, code=9).splitlines(), prefix + ["shell", "reload"])

    def test_legacy_runtime_is_migrated_only_inside_private_xdg(self):
        self.runtime.mkdir()
        self.runtime.chmod(0o775)
        (self.runtime / "shell-dir").write_text(str(self.shell) + "\n")
        self.assertEqual(self.invoke("path", KAMIMUSUBI_DIR="").strip(), str(self.shell))
        self.assertEqual(self.runtime.stat().st_mode & 0o777, 0o700)
        self.stub("mock-qs", "exit 0")
        self.runtime.chmod(0o775)
        self.invoke("run", binary=MOCK_CLI)
        self.assertEqual(self.runtime.stat().st_mode & 0o777, 0o700)
        self.runtime.chmod(0o775)
        self.home.chmod(0o755)
        self.invoke("run", binary=MOCK_CLI, code=1)
        self.assertEqual(self.runtime.stat().st_mode & 0o777, 0o775)

    def test_missing_config_home_never_modifies_working_directory(self):
        self.stub("systemctl", ': > calls; exit 0')
        del self.env["HOME"]
        dropin = self.home / ".config/systemd/user/kamimusubi.service.d/dev.conf"
        dropin.parent.mkdir(parents=True)
        dropin.write_text("untouched")
        (self.shell / "config.json.template").write_text("{}")
        for args in (["prod"], ["dev", self.shell], ["status"], ["init-config"]):
            self.invoke(*args, code=1)
            self.assertEqual(dropin.read_text(), "untouched")
        self.assertFalse((self.home / ".config/kamimusubi/config.json").exists())
        self.assertFalse(self.log.exists())
        self.invoke("init-config", KAMIMUSUBI_CONFIG="custom.json")
        self.assertEqual((self.home / "custom.json").read_text(), "{}")
        self.invoke("init-config", XDG_CONFIG_HOME=str(self.home / "xdg"))
        self.assertEqual((self.home / "xdg/kamimusubi/config.json").read_text(), "{}")

    def test_dev_from_symlinked_working_directory(self):
        self.stub("systemctl", "exit 0")
        (self.home / "shell.qml").touch()
        child = self.shell / "work"
        child.mkdir()
        (child / "shell.qml").touch()
        alias = self.home / "alias"
        alias.symlink_to(child)
        for args, expected in [([], child), ([".."], self.shell)]:
            result = subprocess.run([CLI, "dev", *args], cwd=alias, env=self.env | {"PWD": str(alias)},
                                    capture_output=True, text=True, check=True, timeout=5)
            self.assertIn(f"dev mode: {expected}\n", result.stdout)
            dropin = self.home / ".config/systemd/user/kamimusubi.service.d/dev.conf"
            self.assertIn(f'Environment="KAMIMUSUBI_DIR={expected}"', dropin.read_text())

    def test_service_switching(self):
        self.stub("systemctl", 'echo "$*" >> "$HOME/calls"; [[ $2 != status ]]')
        target = self.home / '100% "dev"'
        target.mkdir()
        (target / "shell.qml").touch()
        self.env["XDG_CONFIG_HOME"] = str(self.home / "config")
        dropin = self.home / "config/systemd/user/kamimusubi.service.d"
        self.invoke("dev", target)
        (dropin / "other.conf").touch()
        status = self.invoke("status")
        self.assertIn(f"Mode:        dev ({target})", status)
        self.assertIn(f"Active dir:  {self.shell}", status)
        self.invoke("prod")
        self.assertFalse((dropin / "dev.conf").exists())
        self.assertTrue((dropin / "other.conf").exists())
        self.invoke("restart")
        switch = ["--user daemon-reload", "--user restart kamimusubi.service"]
        self.assertEqual(self.log.read_text().splitlines(), [
            *switch, "--user status kamimusubi.service --no-pager", *switch, switch[-1]])

    def test_failed_reload_does_not_restart(self):
        self.stub("systemctl", 'echo "$*" >> "$HOME/calls"; exit 11')
        self.invoke("dev", code=1)
        self.assertFalse(self.log.exists())
        self.assertEqual(self.invoke("dev", self.shell, code=11), "")
        self.assertEqual(self.log.read_text(), "--user daemon-reload\n")

    def test_power_actions(self):
        self.assertEqual(self.invoke("__power", "check", self.shell).splitlines(), [
            "lock no-locker", "logout no-session", "suspend missing", "reboot missing", "shutdown missing"])
        self.stub("systemctl", 'echo "$*" >> "$HOME/calls"; exit 8')
        self.stub("hyprctl", 'echo "$*" >> "$HOME/calls"; echo ok')
        self.stub("busctl", """case "${!#}" in
  CanSuspend) echo 's "yes"' ;;
  CanReboot) echo 's "challenge"' ;;
  *) echo invalid ;;
esac""")
        (self.shell / "modal-lock.qml").touch()
        self.assertEqual(self.invoke("__power", "check", self.shell, WAYLAND_DISPLAY="mock",
                                     HYPRLAND_INSTANCE_SIGNATURE="mock").splitlines(), [
            "lock yes", "logout yes", "suspend yes", "reboot challenge", "shutdown unknown"])
        self.invoke("__power", "logout")
        for name in ("suspend", "reboot", "shutdown"):
            self.invoke("__power", name, code=8)
        self.invoke("__power", "unknown", code=2)
        self.assertEqual(self.log.read_text().splitlines(),
                         ["eval hl.dispatch(hl.dsp.exit())", "suspend", "reboot", "poweroff"])

    def test_completion_without_session(self):
        self.assertNotIn("__", self.invoke("--help"))
        for args, expected in [
            ([], "completion dev help init-config ipc lock path prod reload restart run status"),
            (["ipc", "audio"], "up down mute micMute"),
            (["ipc", "updates"], "launch refresh status"),
            (["ipc", "panel", "toggle"], "launcher clipboard notifications control-center wallpaper emoji power tray"),
        ]:
            lines = self.invoke("__complete", *args, "").splitlines()
            self.assertEqual({s.split("\t")[0] for s in lines[:-1]}, set(expected.split()))
        for cmd in ("run", "dev"):
            self.assertEqual(self.invoke("__complete", cmd, "").strip(), ":16")
        self.assertFalse(self.runtime.exists())

    def test_stop_streaming_helpers_reaps_children(self):
        # Substitute only the child tools. No desktop session or microphone is used.
        images = self.home / "images"
        images.mkdir()
        (images / "image.jpg").touch()
        cache = self.home / "thumbs"
        (self.home / "find").symlink_to(shutil.which("find"))
        for tool, args in [
            ("parec", ["__mic-level", "--", "mock"]),
            ("vipsthumbnail", ["__wallpaper-scan", "--", images, cache]),
        ]:
            with self.subTest(tool=tool):
                self.stub(tool, 'echo $$ > "$HOME/calls"; exec /usr/bin/sleep 15')
                self.log.unlink(missing_ok=True)
                with subprocess.Popen([CLI, *args], env=self.env, stdout=subprocess.PIPE) as proc:
                    try:
                        for _ in range(200):
                            if self.log.exists() and self.log.stat().st_size:
                                break
                            time.sleep(0.01)
                        child = int(self.log.read_text())
                    finally:
                        proc.terminate()
                        proc.wait(timeout=3)
                    self.assertEqual(proc.returncode, 0)
                    self.assertFalse(Path(f"/proc/{child}").exists())
        self.assertEqual(list(cache.iterdir()), [])

    def test_mic_level_stops_when_reader_disconnects(self):
        self.stub("parec", 'echo $$ > "$HOME/calls"; exec /usr/bin/cat /dev/zero')
        with subprocess.Popen([CLI, "__mic-level", "--", "mock"], env=self.env,
                              stdout=subprocess.PIPE) as proc:
            proc.stdout.close()
            self.assertEqual(proc.wait(timeout=3), 0)
            self.assertFalse(Path(f"/proc/{int(self.log.read_text())}").exists())

    @unittest.skipUnless(shutil.which("zsh"), "requires zsh")
    def test_zsh_compinit(self):
        (self.home / "_kamimusubi").write_text(self.invoke("completion", "zsh"))
        (self.home / "kamimusubi").symlink_to(CLI)
        result = subprocess.run(["zsh", "-f", "-c", """
fpath=("$HOME" $fpath)
autoload -Uz compinit
compinit -D -u
[[ ${_comps[kamimusubi]} = _kamimusubi ]] || exit 1
words=(kamimusubi ipc audio mic)
CURRENT=${#words}
_describe() { print -l -- "${completions[@]}"; }
_kamimusubi
"""], env=self.env | {"PATH": str(self.home) + os.pathsep + os.defpath}, cwd=self.home,
                                capture_output=True, text=True, timeout=8)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("micMute", result.stdout.splitlines())
