"""Run lock display components offscreen, without acquiring a session lock."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which("qs") and shutil.which("dbus-run-session"), "requires qs and dbus")
class LockDisplayTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        for folder in ("core", "modules", "services"):
            shutil.copytree(ROOT / folder, self.base / folder)

    def run_qml(self, body):
        (self.base / "shell.qml").write_text("""
import QtQuick
import Quickshell
import "modules/controlcenter"
import "modules/lock"
import "services"

ShellRoot {
    Component { id: lockDefinition; LockScreen {} }
    Component { id: cardDefinition; MediaCard {} }
    Component { id: pageDefinition; MediaPage {} }
    Component { id: popupDefinition; MediaSourcePopup {} }
    function finish(ok) {
        console.log(ok ? "DISPLAY_OK" : "DISPLAY_FAILED");
        Qt.quit();
    }
    Timer { interval: 5000; running: true; onTriggered: finish(false) }
""" + body + "\n}\n")
        result = subprocess.run(
            ["dbus-run-session", "--", "qs", "--no-color", "-p", str(self.base)],
            env=dict(HOME=str(self.base), XDG_RUNTIME_DIR=str(self.base), QT_QPA_PLATFORM="offscreen",
                     LANG="C.UTF-8", PATH=str(self.base) + os.pathsep + os.defpath),
            cwd=self.base, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=8,
        )
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("DISPLAY_OK", result.stdout)
        return result.stdout

    def test_keyboard_hotplug(self):
        jp = dict(main=False, active_keymap="Japanese", capsLock=True)
        uk = dict(main=True, active_keymap="English (UK)", capsLock=False)
        for i, keyboards in enumerate(([jp, uk], [jp], [], [jp], None, [uk])):
            raw = json.dumps(dict(keyboards=keyboards)) if keyboards is not None else "invalid"
            (self.base / f"devices{i}").write_text(raw)
        stub = self.base / "hyprctl"
        stub.write_text("""#!/bin/sh
test "$*" = "devices -j" || exit 1
for file in devices*; do
    cat "$file"
    rm "$file"
    break
done
""")
        stub.chmod(0o755)
        log = self.run_qml("""
    LockKeyboard {
        active: true
        property int count: 0
        onLabelChanged: {
            console.log("LAYOUT", JSON.stringify(label));
            if (++count === 6) finish(true);
        }
    }
""")
        labels = [json.loads(line.split("LAYOUT ")[1]) for line in log.splitlines() if "LAYOUT " in line]
        self.assertEqual(labels, ["UK   ·   Caps Lock off", "JP   ·   Caps Lock on", "",
                                  "JP   ·   Caps Lock on", "", "UK   ·   Caps Lock off"])

    def test_selection_crosses_processes_and_falls_back(self):
        # Use equal identities to exercise multiple instances of the same app.
        players = """
    property var a: ({identity: "Browser", dbusName: "org.mpris.MediaPlayer2.a", isPlaying: true})
    property var b: ({identity: "Browser", dbusName: "org.mpris.MediaPlayer2.b", isPlaying: false})
"""
        self.run_qml(players + """
    Timer {
        interval: 100; running: true
        onTriggered: {
            if (MediaService.resolvePlayer([b, a]) !== a) return finish(false);
            MediaService.select(a);
            MediaService.select(b);
            finish(MediaService.resolvePlayer([a, b]) === b);
        }
    }
""")
        path = self.base / "kamimusubi/media-player"
        self.assertEqual(path.read_text(), "org.mpris.MediaPlayer2.b")
        self.run_qml(players + """
    Timer {
        interval: 20; running: true; repeat: true
        onTriggered: {
            if (MediaService.resolvePlayer([a, b]) !== b) return;
            finish(MediaService.resolvePlayer([a]) === a &&
                   MediaService.resolvePlayer([]) === null);
        }
    }
""")
