"""App-launch scoring and isolated Quickshell IPC integration tests."""
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest

from cli_bin import CLI


ROOT = Path(__file__).resolve().parents[1]
WRITER = [CLI, "__app-history", "--"]


class AppHistoryTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.history = self.base / "state/kamimusubi/app-history.json"

    def record(self, *keys):
        subprocess.run([*WRITER, self.history, *keys], check=True, timeout=10)

    def scores(self):
        data = json.loads(self.history.read_text())
        self.assertEqual(data["version"], 2)
        return data["scores"]

    def test_legacy_history_and_aging(self):
        self.history.parent.mkdir(parents=True)
        self.history.write_text('{"kitty.desktop":2,"kitty":1,"bad":false,"old":0.000101}')
        self.record("kitty", "thunar")
        self.assertEqual(self.scores(), {"kitty": (3 * 0.99 + 1) * 0.99, "thunar": 1})
        self.record(*(f"app{i}" for i in range(120)))
        self.assertEqual(len(self.scores()), 100)

    def test_concurrent_writers(self):
        with ThreadPoolExecutor(max_workers=6) as pool:
            list(pool.map(self.record, ["kitty", "thunar"] * 8))
        scores = self.scores()
        self.assertEqual(set(scores), {"kitty", "thunar"})
        self.assertAlmostEqual(sum(scores.values()), sum(0.99 ** i for i in range(16)))

    def test_stable_ties_and_literal_ids(self):
        self.history.parent.mkdir(parents=True)
        keys = [f"app{i}" for i in reversed(range(100))]
        self.history.write_text(json.dumps(dict.fromkeys(keys, 1)))
        self.record("--help")
        self.record("--help")
        self.assertEqual(list(self.scores()), ["--help", *keys[:99]])

    def test_invalid_history_is_not_overwritten(self):
        self.history.parent.mkdir(parents=True)
        for raw in ('{', '[]', '{"version":3,"scores":{}}', '{"version":2,"scores":[]}'):
            self.history.write_text(raw)
            result = subprocess.run([*WRITER, self.history, "kitty"], capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(self.history.read_text(), raw)

    @unittest.skipUnless(shutil.which("qs"), "Quickshell is required")
    def test_launcher_open_during_external_launch(self):
        for folder in ("core", "services"):
            shutil.copytree(ROOT / folder, self.base / folder)
        env = {
            "KAMIMUSUBI_CLI": str(CLI),
            "HOME": str(self.base), "PATH": os.environ["PATH"],
            "XDG_STATE_HOME": str(self.base / "state"), "XDG_RUNTIME_DIR": str(self.base),
            "QT_QPA_PLATFORM": "offscreen", "LANG": "C.UTF-8",
        }
        self.record("legacy")
        shell = self.base / "shell.qml"
        modal = self.base / "modal.qml"
        shell.write_text('''import QtQuick
import Quickshell
import "core"
ShellRoot {
    Component.onCompleted: ShellState.standaloneModal = true
    Ipc {}
}
''')
        modal.write_text('''import Quickshell
import Quickshell.Io
import "services"
ShellRoot {
    IpcHandler {
        target: "test"
        function score(key: string): string {
            return String(AppHistoryService.getScore({id: key}));
        }
        function activate(): string {
            AppHistoryService.recordLaunch({id: "kitty"});
            AppHistoryService.recordLaunch({id: "thunar.desktop"});
            return "ok";
        }
    }
}
''')
        for file in (shell, modal):
            proc = subprocess.Popen(["qs", "-p", file], env=env, stdout=subprocess.DEVNULL,
                                    stderr=subprocess.DEVNULL)
            self.addCleanup(proc.wait, timeout=5)
            self.addCleanup(proc.terminate)

        def expect(file, expected, *args):
            for _ in range(60):
                result = subprocess.run(["qs", "ipc", "-p", file, "call", *args],
                                        env=env, text=True, capture_output=True, timeout=3)
                if result.returncode == 0 and result.stdout.strip() == expected:
                    return
                if result.returncode == 0 and args[1] != "score":
                    break
                time.sleep(0.05)
            self.fail(f"{args}: {result.stdout} {result.stderr}")

        expect(modal, "1", "test", "score", "legacy")
        expect(shell, "queued", "launcher", "record", "kitty.desktop")
        expect(modal, "1", "test", "score", "kitty")
        expect(modal, "ok", "test", "activate")
        expect(modal, "1", "test", "score", "thunar")
        scores = self.scores()
        self.assertEqual(set(scores), {"legacy", "kitty", "thunar"})
        self.assertAlmostEqual(scores["legacy"], 0.99 ** 3)
        self.assertAlmostEqual(scores["kitty"], 1.99 * 0.99)
