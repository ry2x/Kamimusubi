"""Send notifications to an isolated Quickshell server with a silent player."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
TOOLS = ("qs", "dbus-run-session", "notify-send", "gdbus")
NAME = "string:sound-name:message-new-instant"
FILE = "string:sound-file:/tmp/a sound $(ignored).oga"


@unittest.skipUnless(all(map(shutil.which, TOOLS)), "Quickshell and D-Bus test tools required")
class NotificationSoundTest(unittest.TestCase):
    def test_delivery(self):
        cases = [
            dict(hints=[NAME]),
            dict(hints=[NAME], prefs={"playSounds": False}),
            dict(hints=[NAME], dnd=True),
            dict(hints=[NAME], dnd=True, critical=True),
            dict(hints=["string:sound-name:dialog-warning"], dnd=True, critical=True,
                 prefs={"allowCriticalInDnd": True}),
            dict(hints=[NAME], dnd=True, critical=True,
                 prefs={"allowCriticalInDnd": True, "mutedApps": ["Demo"]}),
            dict(hints=[NAME, "boolean:suppress-sound:true"]),
            dict(hints=[FILE, NAME], prefs={"showBanners": False}),
            dict(hints=[]),
            dict(hints=["string:sound-name:missing"]),
            dict(hints=["string:sound-file:https://example.invalid/audio.ogg"]),
            dict(hints=["string:sound-name:bell"], transient=True),
            dict(hints=[NAME], prefs={"mutedApps": ["Demo"]}),
            dict(hints=[NAME], critical=True, dnd=True,
                 prefs={"playSounds": False, "allowCriticalInDnd": True}),
        ]
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            for folder in ("core", "services"):
                shutil.copytree(ROOT / folder, base / folder)
            player = base / "canberra-gtk-play"
            player.write_text("""#!/bin/sh
printf '%s\\n' "$@" >> "$HOME/played"
test "$1" != "--id=missing"
""")
            player.chmod(0o755)
            (base / "shell.qml").write_text(SHELL.replace("TEST_CASES", json.dumps(cases)))
            result = subprocess.run(
                ["dbus-run-session", "--", "qs", "--no-color", "-p", directory],
                cwd=directory,
                env={
                    "HOME": directory,
                    "XDG_RUNTIME_DIR": directory,
                    "QT_QPA_PLATFORM": "offscreen",
                    "PATH": directory + os.pathsep + os.environ["PATH"],
                },
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=15,
            )
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertIn("'sound'", result.stdout)
            self.assertIn("RESULT 13 1 true", result.stdout)
            self.assertIn("BANNERS 0,1,4,6,8,9,10,13", result.stdout)
            self.assertEqual((base / "played").read_text().splitlines(), [
                "--id=message-new-instant", "--id=dialog-warning",
                "--file=/tmp/a sound $(ignored).oga", "--id=missing", "--id=bell",
            ], result.stdout)


SHELL = '''
import QtQuick
import Quickshell
import Quickshell.Io
import "core"
import "services"

ShellRoot {
    readonly property var cases: TEST_CASES
    Component.onCompleted: {
        ShellState.standaloneModal = true;
        NotificationService.setDndDuration("off");
        sender.exec(["gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications",
                     "--object-path", "/org/freedesktop/Notifications",
                     "--method", "org.freedesktop.Notifications.GetCapabilities"]);
    }
    Process {
        id: sender
        stdout: StdioCollector { onStreamFinished: console.log(this.text) }
        onExited: code => {
            if (code !== 0) Qt.quit();
            else nextCase.restart();
        }
    }
    Timer {
        id: nextCase
        interval: 100
        property int index: 0
        onTriggered: {
            if (index === cases.length) {
                const service = NotificationService;
                const banners = service.items.filter(it => it.popupVisible).reverse();
                console.log("BANNERS", banners.map(it => it.summary.slice(5)).join(","));
                const failedSound = service.items.find(it => it.summary === "case-9");
                console.log("RESULT", service.items.length, service.transientPopups.length,
                            failedSound && failedSound.popupVisible);
                Qt.quit();
                return;
            }
            const test = cases[index];
            Config.applyConfigJson(JSON.stringify({notifications: test.prefs || {}}));
            NotificationService.setDndDuration(test.dnd ? "manual" : "off");
            const args = ["notify-send", "-a", "Demo", "-t", "15000"];
            for (const hint of test.hints) args.push("-h", hint);
            if (test.critical) args.push("-u", "critical");
            if (test.transient) args.push("-e");
            args.push("case-" + index++);
            sender.exec(args);
        }
    }
}
'''
