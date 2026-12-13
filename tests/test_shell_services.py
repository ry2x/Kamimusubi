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

    def test_weather_changes_location_ignores_late_results_and_recovers(self):
        # Drive the real response handler without contacting a weather endpoint.
        service = self.base / "services/WeatherService.qml"
        source = service.read_text()
        self.assertIn("new XMLHttpRequest()", source)
        service.write_text(source.replace("new XMLHttpRequest()", "root.fakeRequest()")
                           .replace("    id: root", """    id: root
    property var requests: []
    function fakeRequest() {
        const request = {open: () => {}, send: () => {}, readyState: XMLHttpRequest.DONE};
        requests.push(request);
        return request;
    }
    function reply(index, status, temp) {
        const request = requests[index];
        request.status = status;
        request.responseText = JSON.stringify({current_condition: [{temp_C: temp, weatherCode: 113}]});
        request.onreadystatechange();
    }"""))
        self.run_qml("""
    LockWeather { id: weather }
    property var service: WeatherService
    Timer {
        interval: 80; running: true; repeat: true
        property int stage: 0
        property int old: 0
        onTriggered: {
            switch (stage++) {
            case 0:
                service.reply(service.requests.length - 1, 200, 17);
                break;
            case 1:
                if (weather.tempText !== "17°") return finish(false);
                service.refresh();
                old = service.requests.length - 1;
                Config.weatherLocation = "Elsewhere";
                if (weather.available) return finish(false);
                service.reply(old + 1, 503, 0);
                service.reply(old, 200, 42);
                break;
            case 2:
                if (weather.available || service.available || !service.failed) return finish(false);
                service.refresh();
                service.reply(service.requests.length - 1, 200, 0);
                break;
            case 3:
                finish(weather.available && weather.tempText === "0°" && weather.iconName === "sun");
                return;
            }
            weather.refresh();
        }
    }
""")

    def test_lock_weather_expires_and_clears_bad_or_missing_data(self):
        self.run_qml("""
    LockWeather { id: weather }
    FileView { id: writer; path: Config.weatherLockStatePath; blockWrites: true; printErrors: false }
    Process { id: remove; command: ["rm", Config.weatherLockStatePath] }
    Timer {
        interval: 80; running: true; repeat: true
        property int stage: 0
        function write(temp) {
            writer.setText(JSON.stringify({available: true, updatedMs: Date.now(),
                locationKey: Config.weatherLocationKey, tempText: temp, iconName: "sun"}));
        }
        onTriggered: {
            switch (stage++) {
            case 0: write("17°"); break;
            case 1:
                if (!weather.available) return finish(false);
                weather.nowMs = weather.snapshot.updatedMs + Config.weatherStaleMs;
                if (weather.available || weather.tempText) return finish(false);
                write("18°"); break;
            case 2:
                if (weather.tempText !== "18°") return finish(false);
                writer.setText("{"); break;
            case 3:
                if (weather.available || weather.tempText) return finish(false);
                write("19°"); break;
            case 4:
                if (weather.tempText !== "19°") return finish(false);
                remove.running = true;
                return;
            case 5: break;
            case 6: finish(!weather.available && !weather.tempText); return;
            }
            weather.refresh();
        }
    }
""")

    def test_cava_uses_packaged_config_and_stops_on_close(self):
        self.stub("cava", """
test "$1" = -p && test -r "$2" || exit 1
echo "$$ $2" >> "$HOME/starts"
case $(wc -l < "$HOME/starts") in
    1) exit 0 ;;
    2) exit 1 ;;
esac
echo '50;10;20;30;'
exec sleep 6
""")
        temp = self.base / "temp"
        temp.mkdir()
        self.run_qml("""
    Timer {
        interval: 150; running: true; repeat: true
        property int step: 0
        onTriggered: {
            if (step === 8) return finish(CavaService.bars[0] === 0);
            if (step % 2 === 0) {
                CavaService.active = true;
                ShellState.activePanel = "control-center";
            } else {
                if (step > 3 && CavaService.bars[0] !== 0.5) return finish(false);
                ShellState.activePanel = "";
            }
            step++;
        }
    }
""", TMPDIR=str(temp))
        starts = (self.base / "starts").read_text().splitlines()
        self.assertEqual(len(starts), 4)
        for line in starts:
            pid, path = line.split(" ", 1)
            self.assertEqual(Path(path), self.base / "scripts/cava-spectrum.conf")
            with self.assertRaises(ProcessLookupError):
                os.kill(int(pid), 0)
        self.assertEqual(list(temp.iterdir()), [])

    def test_power_availability_confirmation_and_failure_feedback(self):
        self.stub("busctl", """
case "${!#}" in
    CanSuspend) echo 's "na"' ;;
    CanReboot) echo 's "challenge"' ;;
    CanPowerOff) echo 's "no"' ;;
    *) exit 1 ;;
esac
""")
        self.stub("systemctl", 'echo "$*" >> "$HOME/actions"; exit 1')
        self.run_qml("""
    PowerPage { id: page; width: 320 }
    Component.onCompleted: ShellState.standaloneModal = true
    Timer {
        interval: 50; running: true; repeat: true
        property int step: 0
        onTriggered: {
            if (PowerService.checking) return;
            const action = name => page.actions.find(a => a.id === name);
            switch (step) {
            case 0:
                if (PowerService.canRun("lock") || PowerService.canRun("logout") ||
                    PowerService.canRun("suspend") || PowerService.canRun("shutdown") ||
                    !PowerService.canRun("reboot") ||
                    PowerService.description("suspend", "") !== "Unsupported on this system" ||
                    PowerService.description("shutdown", "") !== "Permission denied" ||
                    PowerService.description("reboot", "") !== "Authentication required")
                    return finish(false);
                page.choose(action("suspend"));
                page.choose(action("shutdown"));
                if (page.pending) return finish(false);
                page.choose(action("reboot"));
                if (!page.pending || PowerService.busy) return finish(false);
                page.pending = null;
                page.confirmPending();
                break;
            case 1:
                page.choose(action("reboot"));
                page.confirmPending();
                page.confirmPending();
                break;
            case 2:
                if (PowerService.busy || !ShellState.osdVisible) return;
                finish(!page.pending && ShellState.osdLabel === "Restart" && ShellState.osdText === "Failed");
                return;
            }
            step++;
        }
    }
""")
        self.assertEqual((self.base / "actions").read_text().splitlines(), ["reboot"])

    def test_power_probe_errors_inhibitors_and_suspend(self):
        self.stub("busctl", """
case "${!#}" in
    CanSuspend) echo 's "yes"' ;;
    CanReboot) echo 's "inhibitor-blocked"' ;;
    *) exit 1 ;;
esac
""")
        self.stub("systemctl", 'echo "$*" >> "$HOME/actions"')
        self.run_qml("""
    PowerPage { id: page; width: 320 }
    Component.onCompleted: ShellState.standaloneModal = true
    Timer {
        interval: 50; running: true; repeat: true
        property bool sent: false
        onTriggered: {
            if (PowerService.checking || PowerService.busy) return;
            if (sent) return finish(!ShellState.osdVisible);
            if (PowerService.canRun("reboot") || PowerService.canRun("shutdown") ||
                PowerService.description("reboot", "") !== "Blocked by another app" ||
                PowerService.description("shutdown", "") !== "Could not check availability")
                return finish(false);
            page.choose(page.actions.find(a => a.id === "suspend"));
            sent = true;
        }
    }
""")
        self.assertEqual((self.base / "actions").read_text().splitlines(), ["suspend"])

    def test_logout_and_shutdown_require_confirmation(self):
        self.stub("busctl", """echo 's "yes"'""")
        self.stub("systemctl", 'echo "$*" >> "$HOME/actions"')
        self.stub("hyprctl", 'echo "$*" >> "$HOME/actions"; echo "Lua error"')
        self.run_qml("""
    PowerPage { id: page; width: 320 }
    Component.onCompleted: ShellState.standaloneModal = true
    Timer {
        interval: 50; running: true; repeat: true
        property int step: 0
        onTriggered: {
            if (PowerService.checking || PowerService.busy) return;
            const action = name => page.actions.find(a => a.id === name);
            switch (step++) {
            case 0:
                page.choose(action("logout"));
                if (!page.pending || PowerService.busy) return finish(false);
                page.confirmPending();
                break;
            case 1:
                if (ShellState.osdLabel !== "Log out" || ShellState.osdText !== "Failed")
                    return finish(false);
                page.choose(action("shutdown"));
                if (!page.pendingDanger || PowerService.busy) return finish(false);
                page.confirmPending();
                break;
            case 2: finish(!page.pending); break;
            }
        }
    }
""", HYPRLAND_INSTANCE_SIGNATURE="test")
        self.assertEqual((self.base / "actions").read_text().splitlines(),
                         ["eval hl.dispatch(hl.dsp.exit())", "poweroff"])
