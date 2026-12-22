"""Exercise the real runner with an isolated runtime and no Wayland session."""
import fcntl
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest

from cli_bin import MOCK_CLI as CLI

ROOT = Path(__file__).resolve().parents[1]


class LockTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.runtime = self.base / "kamimusubi"
        self.env = dict(HOME=tmp.name, XDG_RUNTIME_DIR=tmp.name, KAMIMUSUBI_DIR=tmp.name,
                        KAMIMUSUBI_CLI=str(CLI),
                        PATH=tmp.name + os.pathsep + os.defpath)
        for name in ("modal-lock.qml", "shell.qml"):
            (self.base / name).touch()
        self.stub("systemctl", "exit 1")
        self.stub("pidof", "exit 1")
        self.stub("hyprlock", 'echo fallback >> "$HOME/calls"; exit 1')
        self.stub("mock-qs", """
echo "$QSG_RHI_BACKEND" > "$HOME/backend"
echo primary >> "$HOME/calls"
case "$MODE" in
    fail) exit 1 ;;
    stale) echo 1 > "$HOME/kamimusubi/lock.ready" ;;
    *) sleep 0.15; "$KAMIMUSUBI_CLI" __lock-ready || exit 1 ;;
esac
for i in {1..100}; do
    [[ -e "$HOME/stop" ]] && exit 0
    sleep 0.05
done
""")
        self.addCleanup(self.stop_runner)

    def stop_runner(self):
        (self.base / "stop").touch()
        for _ in range(100):
            if not (self.runtime / "lock.state").exists():
                break
            time.sleep(0.01)

    def stub(self, name, body):
        path = self.base / name
        path.write_text("#!/bin/bash\n" + body + "\n")
        path.chmod(0o755)

    def start(self, mode="ready"):
        return subprocess.Popen([CLI, "lock"], cwd=self.base, env=self.env | {"MODE": mode},
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def calls(self):
        return (self.base / "calls").read_text().splitlines()

    def test_concurrent_requests_wait_for_confirmation(self):
        self.env["QSG_RHI_BACKEND"] = "vulkan"
        requests = [self.start() for _ in range(4)]
        for request in requests:
            self.assertEqual(request.wait(timeout=5), 0)
            self.assertEqual((self.runtime / "lock.ready").read_text(),
                             (self.runtime / "lock.state").read_text())
        self.assertEqual(self.start().wait(timeout=3), 0)
        self.assertEqual(self.calls(), ["primary"])
        self.assertEqual((self.base / "backend").read_text().strip(), "opengl")
        self.stop_runner()
        self.assertFalse((self.runtime / "lock.ready").exists())

    def test_timeout_and_stale_marker_do_not_start_another_locker(self):
        requests = [self.start("stale") for _ in range(2)]
        for request in requests:
            self.assertEqual(request.wait(timeout=5), 2)
        self.assertEqual(self.calls(), ["primary"])

    def test_slow_probe_and_scope_failure_survive_request_timeout(self):
        self.stub("systemctl", "sleep 2.25; exit 0")
        self.stub("systemd-run", 'echo scope >> "$HOME/calls"; exit 1')
        self.assertEqual(self.start().wait(timeout=4), 2)
        for _ in range(150):
            if (self.runtime / "lock.ready").exists():
                break
            time.sleep(0.02)
        self.assertTrue((self.runtime / "lock.ready").exists())
        self.assertEqual(self.calls(), ["scope", "primary"])

    def test_guard_outlives_runner_for_both_lockers(self):
        for name in ("mock-qs", "hyprlock"):
            with self.subTest(locker=name):
                if name == "hyprlock":
                    (self.base / "modal-lock.qml").unlink()
                self.stub(name, """
echo "$0" >> "$HOME/calls"
touch "$HOME/running"
for i in {1..150}; do
    [[ -e "$HOME/stop" ]] && break
    sleep 0.05
done
""")
                guard = self.runtime / "lock.flock"
                with subprocess.Popen([CLI, "__lock-run", self.base], env=self.env) as runner:
                    try:
                        for _ in range(100):
                            if (self.base / "running").exists():
                                break
                            time.sleep(0.02)
                        self.assertTrue((self.base / "running").exists())
                        runner.kill()
                        runner.wait(timeout=2)
                        with guard.open() as fd, self.assertRaises(BlockingIOError):
                            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                        self.assertEqual(self.start().wait(timeout=4), 2)
                        self.assertEqual(self.calls(), [str(self.base / name)])
                    finally:
                        (self.base / "stop").touch()
                        if runner.poll() is None:
                            runner.kill()
                with guard.open() as fd:
                    for _ in range(100):
                        try:
                            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                            break
                        except BlockingIOError:
                            time.sleep(0.02)
                    else:
                        self.fail("guard was not released by the locker")
                for marker in ("stop", "running", "calls", "kamimusubi/lock.state"):
                    (self.base / marker).unlink()

    def test_external_hyprlock_is_not_started_twice(self):
        (self.base / "modal-lock.qml").unlink()
        self.stub("pidof", '[[ "$1" == hyprlock ]]')
        self.assertEqual(self.start().wait(timeout=4), 2)
        self.assertFalse((self.base / "calls").exists())

    def test_scope_failure_uses_detached_runner(self):
        self.stub("systemctl", "exit 0")
        self.stub("systemd-run", "exit 1")
        self.assertEqual(self.start().wait(timeout=4), 0)
        self.assertEqual(self.calls(), ["primary"])

    def test_scope_propagates_failure_without_retry(self):
        self.stub("systemctl", "exit 0")
        self.stub("systemd-run", 'while [[ $1 == --* ]]; do shift; done; exec "$@"')
        self.assertEqual(self.start("fail").wait(timeout=4), 1)
        self.assertEqual(self.calls(), ["primary", "fallback"])

    def test_confirmed_locker_exit_does_not_relock(self):
        self.stub("mock-qs", """
echo primary >> "$HOME/calls"
"$KAMIMUSUBI_CLI" __lock-ready || exit 1
exit 9
""")
        self.assertEqual(self.start().wait(timeout=4), 0)
        self.stop_runner()
        self.assertEqual(self.calls(), ["primary"])

    def test_immediate_failure_is_not_success(self):
        self.assertNotEqual(self.start("fail").wait(timeout=5), 0)
        self.assertEqual(self.calls(), ["primary", "fallback"])

    def test_fallback_runs_once_and_never_claims_confirmation(self):
        self.stub("hyprlock", 'echo fallback >> "$HOME/calls"; sleep 0.6')
        request = self.start("fail")
        for _ in range(100):
            status = subprocess.check_output([CLI, "__lock-status"], env=self.env,
                                             text=True).strip()
            if status == "fallback":
                break
            time.sleep(0.01)
        self.assertEqual(status, "fallback")
        self.assertEqual(self.start("fail").wait(timeout=3), 2)
        self.assertEqual(request.wait(timeout=3), 0)
        self.assertEqual(self.calls(), ["primary", "fallback"])

    @unittest.skipUnless(shutil.which("qs") and shutil.which("dbus-run-session"), "requires qs and dbus")
    def test_ipc_reports_failure_and_recovers(self):
        for folder in ("core", "services"):
            shutil.copytree(ROOT / folder, self.base / folder)
        (self.base / "shell.qml").write_text("""
import QtQuick
import Quickshell
import "core"
ShellRoot {
    Ipc {}
    Connections {
        target: ShellState
        function onOsdVisibleChanged() {
            if (ShellState.osdVisible) console.log("OSD", ShellState.osdText);
        }
    }
}
""")
        self.stub("mock-qs", """
echo primary >> "$HOME/calls"
[[ -e "$HOME/retry" ]] || exit 1
"$KAMIMUSUBI_CLI" __lock-ready || exit 1
for i in {1..100}; do
    [[ -e "$HOME/stop" ]] && exit 0
    sleep 0.05
done
""")
        result = subprocess.run(["dbus-run-session", "--", "bash", "-c", """
set -eu
qs --no-color -p "$HOME" >log 2>&1 &
child=$!
trap 'touch stop; kill "$child" 2>/dev/null || true; wait "$child" || true' EXIT
ipc() { qs ipc -p "$HOME" call lock "$1" 2>/dev/null; }
expect() {
    for i in {1..50}; do
        if [[ "$(ipc status)" == "$1" ]]; then return 0; fi
        sleep 0.05
    done
    echo "Expected $1, got $(ipc status)"
    return 1
}
expect unlocked
[[ $(ipc lock) == starting ]]
expect failed
touch retry
[[ $(ipc lock) == starting ]]
expect locked
touch stop
expect unlocked
"""], env=self.env | {"QT_QPA_PLATFORM": "offscreen", "LANG": "C.UTF-8"},
                                cwd=self.base, text=True, capture_output=True, timeout=14)
        log = (self.base / "log").read_text()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr + log)
        self.assertIn("OSD Failed", log)
        self.assertEqual(self.calls(), ["primary", "fallback", "primary"])
