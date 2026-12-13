"""Exercise the real runner with an isolated runtime and no Wayland session."""
import os
from pathlib import Path
import subprocess
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "packaging/kamimusubi/kamimusubi"


class LockTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.runtime = self.base / "kamimusubi"
        self.env = dict(HOME=tmp.name, XDG_RUNTIME_DIR=tmp.name, KAMIMUSUBI_DIR=tmp.name,
                        PATH=tmp.name + os.pathsep + os.defpath)
        self.script = self.base / "scripts/launch-lock.sh"
        self.script.parent.mkdir()
        for name in ("modal-lock.qml", "shell.qml"):
            (self.base / name).touch()
        source = (ROOT / "scripts/launch-lock.sh").read_text()
        self.assertIn("/usr/bin/qs -p", source)
        self.script.write_text(source.replace("/usr/bin/qs -p", "mock-qs -p"))
        self.stub("systemctl", "exit 1")
        self.stub("pidof", "exit 1")
        self.stub("hyprlock", 'echo fallback >> "$HOME/calls"; exit 1')
        self.stub("mock-qs", """
echo primary >> "$HOME/calls"
case "$MODE" in
    fail) exit 1 ;;
    stale) echo 1 > "$HOME/kamimusubi/lock.ready" ;;
    *) sleep 0.15; echo "$KAMIMUSUBI_LOCK_PID" > "$HOME/kamimusubi/lock.ready" ;;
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
        requests = [self.start() for _ in range(4)]
        for request in requests:
            self.assertEqual(request.wait(timeout=5), 0)
            self.assertEqual((self.runtime / "lock.ready").read_text(),
                             (self.runtime / "lock.state").read_text())
        self.assertEqual(self.start().wait(timeout=3), 0)
        self.assertEqual(self.calls(), ["primary"])
        self.stop_runner()
        self.assertFalse((self.runtime / "lock.ready").exists())

    def test_timeout_and_stale_marker_do_not_start_another_locker(self):
        requests = [self.start("stale") for _ in range(2)]
        for request in requests:
            self.assertEqual(request.wait(timeout=5), 2)
        self.assertEqual(self.calls(), ["primary"])

    def test_immediate_failure_is_not_success(self):
        self.assertNotEqual(self.start("fail").wait(timeout=5), 0)
        self.assertEqual(self.calls(), ["primary", "fallback"])
