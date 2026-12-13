"""Isolated Quickshell tests with no access to the desktop session."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which("qs") and shutil.which("dbus-run-session"), "requires qs and dbus")
class ShellServicesTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        for folder in ("core", "modules", "services", "scripts"):
            shutil.copytree(ROOT / folder, self.base / folder)
        self.runtime = self.base / "kamimusubi"
        self.runtime.mkdir()
        for command in ("systemctl", "busctl", "hyprctl", "cava"):
            self.stub(command, "exit 1")

    def stub(self, name, body):
        path = self.base / name
        path.write_text("#!/bin/bash\n" + body + "\n")
        path.chmod(0o755)

    def run_qml(self, body, **env):
        (self.base / "shell.qml").write_text("""
import QtQuick
import Quickshell
import Quickshell.Io
import "core"
import "services"
import "modules/controlcenter"
import "modules/lock"

ShellRoot {
    function finish(ok) {
        console.log(ok ? "TEST_OK" : "TEST_FAILED");
        Qt.quit();
    }
    Timer { interval: 5000; running: true; onTriggered: finish(false) }
""" + body + "\n}\n")
        result = subprocess.run(
            ["dbus-run-session", "--", "qs", "--no-color", "-p", str(self.base)],
            env=dict(HOME=str(self.base), XDG_RUNTIME_DIR=str(self.base), QT_QPA_PLATFORM="offscreen",
                     DBUS_SYSTEM_BUS_ADDRESS="unix:path=/nonexistent", LANG="C.UTF-8",
                     PATH=str(self.base) + os.pathsep + os.defpath) | env,
            cwd=self.base, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=8,
        )
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("TEST_OK", result.stdout)
        return result.stdout

    def test_undo_respects_current_limit_and_replacements(self):
        self.run_qml("""
    Timer {
        interval: 100; running: true
        onTriggered: {
            const ns = NotificationService;
            Config.notificationsMaxCount = 2;
            ns.items = [{id: 2, unread: false}, {id: 1, unread: true}];
            ns.clearAll();
            ns.items = [{id: 3, unread: true}];
            ns.undoClear();
            if (ns.items.map(it => it.id).join() !== "3,2" || ns.unreadCount !== 1)
                return finish(false);
            ns.clearAll();
            ns.items = [{id: 3, unread: false}];
            ns.undoClear();
            if (ns.items.map(it => it.id).join() !== "3,2" || ns.unreadCount !== 0)
                return finish(false);
            ns.clearAll();
            Config.notificationsMaxCount = 1;
            ns.undoClear();
            if (ns.items.length !== 1 || ns.items[0].id !== 3 || ns.unreadCount !== 0 ||
                ShellState.unreadNotifications !== 0 || ns.canUndoClear)
                return finish(false);
            done.start();
        }
    }
    Timer { id: done; interval: 150; onTriggered: finish(true) }
""")
        self.assertEqual((self.runtime / "notifications-count").read_text().strip(), "1")
