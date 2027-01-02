"""Isolated Quickshell tests with no access to the desktop session."""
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
        for command in ("systemctl", "busctl", "hyprctl", "cava", "curl"):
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
import Quickshell.Networking
import "core"
import "services"
import "modules/controlcenter"
import "modules/notifications"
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
            env=dict(KAMIMUSUBI_CLI=str(CLI), HOME=str(self.base), XDG_RUNTIME_DIR=str(self.base), QT_QPA_PLATFORM="offscreen",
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
        self.assertNotIn("XMLHttpRequest", source)
        self.assertIn("function _startFetch(requestId, url)", source)
        service.write_text(source.replace(
            """    function _startFetch(requestId, url) {
        _activeRequestId = requestId;
        _responseBuffer = "";
        weatherFetchProc.command = ["curl", "-fsSL", "--max-time", "15", url];
        weatherFetchProc.running = true;
    }""",
            """    property var requests: []
    function _startFetch(requestId, url) {
        requests.push({id: requestId, url: url});
    }
    function reply(index, status, temp) {
        const request = requests[index];
        _handleResponse(request.id, status === 200, JSON.stringify({current_condition: [{temp_C: temp, weatherCode: 113}]}));
    }""",
        ))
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

    def test_lock_and_power_use_loaded_shell_even_with_stale_environment(self):
        self.stub("record-cli", """
case "$1" in
    __power) echo "$*" >> "$HOME/actions"; echo 'lock yes' ;;
    __lock) echo "$*" >> "$HOME/actions" ;;
    __lock-status) echo unlocked ;;
esac
""")
        self.run_qml("""
    Component.onCompleted: {
        PowerService.refresh();
        ShellState.lockScreen();
    }
    Timer {
        interval: 50; running: true; repeat: true
        onTriggered: {
            if (PowerService.canRun("lock") && !ShellState.locked)
                finish(true);
        }
    }
""", KAMIMUSUBI_CLI=str(self.base / "record-cli"), KAMIMUSUBI_DIR=str(self.base / "stale"))
        self.assertCountEqual((self.base / "actions").read_text().splitlines(),
                              [f"__power check {self.base}", f"__lock {self.base}"])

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

    def test_control_center_loads_pages_on_demand(self):
        self.stub("ddcutil", 'exit 1')
        self.stub("brightnessctl", 'exit 1')
        log = self.run_qml("""
    FloatingWindow {
        visible: true; implicitWidth: 420; implicitHeight: 800
        ControlCenterPages {
            id: pages
            width: 388
            page: ""
            activePopup: ""
            onBack: page = ""
            onRequestPopup: (name, y) => activePopup = name
        }
    }
    Timer {
        interval: 100; running: true; repeat: true
        property int step: 0
        property var wifi: null
        property var names: ["bluetooth", "power-profile", "caffeine", "audio", "display",
                             "media", "resources", "updates", "battery", "power", "settings"]
        function loaded() { return Array.from(pages.children).filter(loader => loader.item); }
        onTriggered: {
            const current = loaded();
            if (step === 0) {
                if (current.length) return finish(false);
                pages.page = "wifi";
            } else if (step === 1) {
                if (current.length !== 1) return finish(false);
                wifi = current[0].item;
                wifi.passwordInput = "sample";
                wifi.showPassword = true;
                wifi.back();
            } else if (step === 2) {
                if (current.length || wifi) return finish(false);
                pages.page = "wifi";
            } else if (step === 3) {
                if (current[0].item.passwordInput || current[0].item.showPassword) return finish(false);
                pages.page = names[0];
            } else if (step < 4 + names.length) {
                if (current.length !== 1 || current[0].item.width !== 388 || pages.implicitHeight <= 0)
                    return finish(false);
                const item = current[0].item;
                if (pages.page === "audio") {
                    item.requestDevicePopup("input", 42);
                    if (item.openPopupMode !== "input") return finish(false);
                } else if (pages.page === "media") {
                    item.requestSourcePopup(42);
                    if (!item.sourcePopupOpen) return finish(false);
                } else if (pages.page === "settings") {
                    item.showFeedback("Saved");
                }
                pages.page = names[step - 3] || "";
            } else if (step === 4 + names.length) {
                if (current.length !== 1 || current[0].visible || current[0].item.feedbackText !== "Saved")
                    return finish(false);
                current[0].item.feedbackText = "";
            } else {
                return finish(current.length === 0);
            }
            step++;
        }
    }
""")
        self.assertNotRegex(log, "Binding loop|TypeError|ReferenceError")


    def test_wifi_native_credentials_and_retry(self):
        self.stub("nmcli", 'touch "$HOME/nmcli-called"; exit 1')
        log = self.run_qml("""
    QtObject {
        id: net
        property string name: "test"
        property int security: WifiSecurityType.Wpa2Psk
        property bool known: true
        property bool connected: false
        property bool received: false
        signal connectionFailed(int reason)
        function connect() { connectionFailed(ConnectionFailReason.NoSecrets); }
        function connectWithPsk(psk) { received = psk === "sample"; }
    }
    FloatingWindow {
        visible: true
        implicitWidth: 420; implicitHeight: 800
        WifiPage { id: wifi; width: 388 }
    }
    Timer {
        interval: 100; running: true
        onTriggered: {
            wifi.connectNetwork(net);
            if (wifi.passwordTargetSsid !== "test") return finish(false);
            wifi.passwordInput = "sample";
            wifi.showPassword = true;
            wifi.submitPassword();
            if (!net.received || !wifi.connectingPassword || wifi.passwordInput || wifi.showPassword)
                return finish(false);
            net.connectionFailed(ConnectionFailReason.NoSecrets);
            if (!wifi.connectError || wifi.connectingPassword || !wifi.passwordPrompt) return finish(false);
            wifi.passwordInput = "retry";
            wifi.submitPassword();
            net.connected = true;
            if (wifi.targetNetwork || wifi.passwordInput || wifi.passwordPrompt) return finish(false);
            net.connected = false;
            wifi.connectNetwork(net);
            wifi.passwordInput = "discard";
            wifi.showPassword = true;
            wifi.visible = false;
            if (wifi.passwordInput || wifi.showPassword || wifi.targetNetwork) return finish(false);
            net.security = WifiSecurityType.Wpa2Eap;
            wifi.visible = true;
            wifi.connectNetwork(net);
            finish(!wifi.passwordPrompt && !!wifi.connectError);
        }
    }
""")
        self.assertNotRegex(log, "Binding loop|TypeError|ReferenceError")
        self.assertFalse((self.base / "nmcli-called").exists())

    def test_connectivity_multiple_adapters_and_service_state(self):
        # Replace only the hardware inputs in the isolated service copy.
        service = self.base / "services/ConnectivityService.qml"
        source = service.read_text().replace("Networking.", "network.").replace("Bluetooth.", "radio.")
        service.write_text(source.replace("    id: root", """
    id: root
    property QtObject network: QtObject {
        property int backend: NetworkBackendType.NetworkManager
        property bool wifiHardwareEnabled: true
        property bool wifiEnabled: true
        property var devices: ({values: [
            {type: DeviceType.Wifi, name: "wlan0", connected: false, nmManaged: true},
            {type: DeviceType.Wifi, name: "wlan1", connected: true, nmManaged: true}
        ]})
    }
    property QtObject radio: QtObject {
        property var defaultAdapter: null
        property var adapters: ({values: [
            {adapterId: "hci0", name: "USB", enabled: true, devices: {values: [{name: "Keyboard", paired: true, connected: false}]}},
            {adapterId: "hci1", name: "PCI", enabled: false, devices: {values: []}}
        ]})
    }
"""))
        self.stub("busctl", """echo 'as 2 "org.bluez" "org.freedesktop.NetworkManager"'""")
        log = self.run_qml("""
    FloatingWindow {
        visible: true; implicitWidth: 420; implicitHeight: 800
        BluetoothPage { id: bt; width: 388 }
        WifiPage { id: wifi; width: 388 }
    }
    Timer {
        interval: 100; running: true; repeat: true
        property int step: 0
        onTriggered: {
            const svc = ConnectivityService;
            if (step++ === 0) {
                if (wifi.wifiDevice.name !== "wlan1" || bt.pairedDevices.length !== 1) return finish(false);
                svc.wifiName = "wlan0";
                svc.adapterId = "hci1";
                if (wifi.wifiDevice.name !== "wlan0" || svc.primaryWifi.name !== "wlan1" ||
                    bt.adapter.adapterId !== "hci1" || bt.pairedDevices.length || bt.btEnabled) return finish(false);
                svc.network.wifiHardwareEnabled = false;
                if (svc.wifiUnavailable !== "Hardware blocked") return finish(false);
                svc.network.devices = {values: []};
                svc.radio.adapters = {values: []};
                svc.nmPresent = false;
                if (svc.wifiUnavailable !== "Service unavailable" || svc.btUnavailable !== "Service unavailable")
                    return finish(false);
                ShellState.activePanel = "control-center";
            } else if (svc.bluezPresent) {
                finish(svc.wifiUnavailable === "No Wi-Fi adapter" && svc.btUnavailable === "No Bluetooth adapter");
            }
        }
    }
""")
        self.assertNotRegex(log, "Binding loop|TypeError|ReferenceError|Unable to assign")

    def test_scans_release_only_owned_devices(self):
        log = self.run_qml("""
    QtObject { id: first; property bool discovering: false }
    QtObject { id: second; property bool discovering: true }
    Loader {
        id: loader
        sourceComponent: DeviceScan {
            device: first
            available: true
            scanProperty: "discovering"
        }
    }
    Timer {
        interval: 100; running: true; repeat: true
        onTriggered: {
            if (!loader.active) return finish(!first.discovering && second.discovering);
            const scan = loader.item;
            scan.toggle();
            if (!first.discovering) return finish(false);
            scan.device = second;
            if (first.discovering) return finish(false);
            scan.toggle();
            scan.available = false;
            if (!second.discovering) return finish(false);
            scan.device = first;
            scan.available = true;
            scan.toggle();
            scan.available = false;
            if (first.discovering) return finish(false);
            scan.available = true;
            scan.toggle();
            loader.active = false;
        }
    }
""")
        self.assertNotRegex(log, "Binding loop|TypeError|ReferenceError")

    def test_history_virtualizes_groups_and_preserves_position(self):
        log = self.run_qml("""
    FloatingWindow {
        visible: true; implicitWidth: 388; implicitHeight: 360
        NotificationHistory {
            id: history
            anchors.fill: parent
            entries: NotificationService.items
        }
    }
    Timer {
        interval: 120; running: true; repeat: true
        property int step: 0
        property var anchor: null
        onTriggered: {
            history.forceLayout();
            const ns = NotificationService;
            switch (step++) {
            case 0:
                const items = [];
                for (let i = 0; i < 60; ++i) {
                    items.push({id: i, appName: "App" + i, summary: "Message", body: "Body",
                                image: "", appIcon: "", actions: [], unread: true,
                                timestamp: Date.now(), urgency: 1});
                }
                items.push(Object.assign({}, items[30], {id: 60}));
                items.push(Object.assign({}, items[30], {id: 61, timestamp: 1}));
                ns.items = items;
                break;
            case 1:
                if (history.count !== 61 || history.itemAtIndex(30) ||
                    history.groups["today:App0"].heading !== "TODAY" ||
                    history.groups["earlier:App30"].heading !== "EARLIER")
                    return finish(false);
                history.positionViewAtIndex(30, ListView.Beginning);
                break;
            case 2:
                anchor = history.itemAtIndex(30);
                if (!anchor) return finish(false);
                history.toggleGroup(anchor.groupKey);
                ns.markRead(30);
                break;
            case 3:
                if (history.itemAtIndex(30) !== anchor || anchor.dataGroup.entries[0].unread)
                    return finish(false);
                ns.removeItem(0);
                break;
            case 4:
                if (!anchor || history.itemAtIndex(29) !== anchor || history.atYBeginning)
                    return finish(false);
                history.positionViewAtBeginning();
                break;
            case 5:
                if (history.itemAtIndex(29)) return finish(false);
                history.positionViewAtIndex(29, ListView.Beginning);
                break;
            case 6:
                const row = history.itemAtIndex(29);
                const group = Array.from(row.children).find(child => child instanceof NotificationGroup);
                if (!group || !group.expanded) return finish(false);
                group.clearGroup();
                break;
            case 7:
                if (history.groups["today:App30"] || ns.items.length !== 59 ||
                    !history.groups["earlier:App30"]) return finish(false);
                ns.clearAll();
                break;
            case 8:
                if (history.count) return finish(false);
                ns.undoClear();
                break;
            case 9:
                if (history.count !== Config.notificationsMaxCount) return finish(false);
                history.entries = ns.items.filter(entry => entry.id === 1);
                break;
            case 10:
                finish(history.count === 1 && history.groups["today:App1"].heading === "TODAY");
                break;
            }
        }
    }
""")
        self.assertNotRegex(log, "Binding loop|TypeError|ReferenceError")

    def test_weather_curl_process_fetch_and_error_recovery(self):
        self.stub("curl", """
if [[ "${!#}" == *"Tokyo"* ]]; then
    printf '%s' '{"current_condition":[{"temp_C":"21","weatherCode":"113","weatherDesc":[{"value":"Sunny"}],"windspeedKmph":"10","humidity":"50"}],"nearest_area":[{"areaName":[{"value":"Tokyo"}]}]}'
    exit 0
fi
exit 22
""")
        log = self.run_qml("""
    property var service: WeatherService
    Timer {
        interval: 80; running: true; repeat: true
        property int stage: 0
        onTriggered: {
            if (stage === 0) {
                if (!service.failed) return;
                Config.weatherLocation = "Tokyo";
                stage = 1;
            } else if (stage === 1) {
                if (!service.available) return;
                finish(service.tempText === "21°" && service.region === "Tokyo" && service.iconName === "sun" && !service.failed);
            }
        }
    }
""")
        self.assertNotRegex(log, "Binding loop|TypeError|ReferenceError")

    def test_control_center_and_notification_center_components_instantiate_cleanly(self):
        log = self.run_qml("""
    FloatingWindow {
        visible: true; implicitWidth: 420; implicitHeight: 800
        Column {
            width: 388
            ResourceRingsCard { id: rings; width: parent.width; compact: false }
            MediaCard { id: media; width: parent.width; compact: false }
        }
    }
    Timer {
        interval: 150; running: true
        onTriggered: {
            rings.compact = true;
            rings.compact = false;
            finish(rings.implicitHeight >= 0 && media.resolvePlayerIcon({desktopEntry: "missing-app", identity: "Missing"}) === "");
        }
    }
""")
        self.assertNotRegex(log, "Binding loop|TypeError|ReferenceError")

    def test_desktop_launch_uses_isolated_argv_and_terminal_directory(self):
        self.stub("systemctl", "exit 0")
        self.stub("systemd-run", """
[[ " $* " == *" --scope "* ]] || exit 2
while [[ $1 != -- ]]; do shift || exit 2; done
shift
printf '%s\\n' "$PWD" "$@" > "$HOME/$1.args"
""")
        self.run_qml("""
    Component.onCompleted: {
        Config.launchDesktopEntry({id: "--app with spaces", runInTerminal: false});
        Config.launchDesktopEntry({runInTerminal: true, workingDirectory: Config.homeDir + "/kamimusubi",
                                   command: ["tool", "$HOME", "--arg", "two words"]});
    }
    FileView { id: gui; path: Config.homeDir + "/gtk-launch.args"; printErrors: false }
    FileView { id: term; path: Config.homeDir + "/mock-terminal.args"; printErrors: false }
    Timer {
        interval: 30; repeat: true; running: true
        onTriggered: {
            gui.reload();
            term.reload();
            if (gui.text() && term.text()) finish(true);
        }
    }
""", TERMINAL="mock-terminal")
        self.assertEqual((self.base / "gtk-launch.args").read_text().splitlines()[1:],
                         ["gtk-launch", "--", "--app with spaces"])
        self.assertEqual((self.base / "mock-terminal.args").read_text().splitlines(),
                         [str(self.runtime), "mock-terminal", "-e", "tool", "$HOME", "--arg", "two words"])

    def test_updates_ipc_launches_guards_and_refreshes_on_exit(self):
        self.stub("systemctl", "exit 0")
        self.stub("systemd-run", """
while [[ $1 != -- ]]; do shift || exit 2; done
shift
export MOCK_SCOPE=yes
exec "$@"
""")
        self.stub("checkupdates", """
if [ -f "$HOME/updated" ]; then
    exit 2
fi
echo "pkg-a 1.0 -> 2.0"
""")
        self.stub("paru", "exit 1")
        self.stub("mock-updater", """
[[ $MOCK_SCOPE == yes ]] || exit 2
echo started >> "$HOME/updater-runs"
while [ ! -f "$HOME/finish-updater" ]; do
    sleep 0.02
done
touch "$HOME/updated"
""")
        config = self.base / "config.json"
        config.write_text(json.dumps({"externalApps": {"updateManager": "mock-updater"}}))
        shell = self.base / "shell.qml"
        shell.write_text("""
import QtQuick
import Quickshell
import "core"
import "services"
ShellRoot {
    Component.onCompleted: ShellState.standaloneModal = true
    Ipc {}
}
""")
        env = dict(
            KAMIMUSUBI_CLI=str(CLI),
            KAMIMUSUBI_CONFIG=str(config),
            HOME=str(self.base),
            XDG_RUNTIME_DIR=str(self.base),
            QT_QPA_PLATFORM="offscreen",
            DBUS_SYSTEM_BUS_ADDRESS="unix:path=/nonexistent",
            LANG="C.UTF-8",
            PATH=str(self.base) + os.pathsep + os.defpath,
        )
        proc = subprocess.Popen(
            ["dbus-run-session", "--", "qs", "--no-color", "-p", str(shell)],
            env=env, cwd=self.base, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
        self.addCleanup(proc.wait, timeout=5)
        self.addCleanup(proc.terminate)

        def ipc(*args):
            for _ in range(60):
                res = subprocess.run(
                    ["qs", "ipc", "-p", str(shell), "call", *args],
                    env=env, cwd=self.base, text=True, capture_output=True, timeout=3,
                )
                if res.returncode == 0:
                    return res.stdout.strip()
                time.sleep(0.05)
            self.fail(f"IPC {args} failed: {res.stdout} {res.stderr}")

        self.assertEqual(ipc("updates", "refresh"), "refreshing")
        for _ in range(40):
            status = json.loads(ipc("updates", "status"))
            if not status["checking"] and status["count"] == 1:
                break
            time.sleep(0.05)
        self.assertEqual(status["count"], 1)
        self.assertFalse(status["updaterRunning"])

        self.assertEqual(ipc("updates", "launch"), "started")
        self.assertEqual(ipc("updates", "launch"), "running")
        self.assertTrue(json.loads(ipc("updates", "status"))["updaterRunning"])

        (self.base / "finish-updater").touch()
        for _ in range(60):
            status = json.loads(ipc("updates", "status"))
            if not status["updaterRunning"] and not status["checking"] and status["count"] == 0:
                break
            time.sleep(0.05)
        self.assertEqual(status["count"], 0)
        self.assertFalse(status["updaterRunning"])
        self.assertEqual((self.base / "updater-runs").read_text().splitlines(), ["started"])

        self.assertEqual(ipc("lock", "lock"), "starting")
        self.assertEqual(ipc("updates", "launch"), "locked")
