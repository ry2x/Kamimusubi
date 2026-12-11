pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../core"

// Per-monitor & All-monitors brightness service (Penpot 38 / 40)
Singleton {
    id: root

    property int percent: 70
    property int _savedPercent: -1
    property bool available: false
    property bool loading: false
    property string backend: "" // "brightnessctl" | "ddcutil"
    // "__all__" or a specific monitor connector name (e.g. "DP-1")
    property string selectedMonitor: "__all__"
    property bool _applyAll: true
    // [{ name, supported, bus, percent, model }]
    property var monitors: []

    signal brightnessChanged(int value)

    readonly property bool isAllSelected: selectedMonitor === "__all__"

    readonly property int supportedMonitorCount: {
        let n = 0;
        for (let i = 0; i < monitors.length; i++) {
            if (monitors[i].supported)
                n++;
        }
        return n;
    }

    readonly property int allPercent: {
        let sum = 0;
        let cnt = 0;
        for (let i = 0; i < monitors.length; i++) {
            if (monitors[i].supported && monitors[i].percent >= 0) {
                sum += monitors[i].percent;
                cnt++;
            }
        }
        return cnt > 0 ? Math.round(sum / cnt) : percent;
    }

    readonly property var activeMonitorInfo: {
        if (isAllSelected)
            return null;
        const target = selectedMonitor || (Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "");
        for (let i = 0; i < monitors.length; i++) {
            if (monitors[i].name === target)
                return monitors[i];
        }
        return monitors.length > 0 ? monitors[0] : null;
    }

    readonly property bool selectedSupported: isAllSelected
        ? available
        : !!(activeMonitorInfo && activeMonitorInfo.supported)

    readonly property string selectedMonitorName: isAllSelected
        ? "All monitors"
        : (activeMonitorInfo ? activeMonitorInfo.name : (selectedMonitor || (Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "")))

    function selectMonitor(name) {
        if (!name)
            return;
        selectedMonitor = name;
        if (name === "__all__") {
            percent = allPercent;
            return;
        }
        for (let i = 0; i < monitors.length; i++) {
            if (monitors[i].name === name) {
                if (monitors[i].supported && monitors[i].percent >= 0)
                    percent = monitors[i].percent;
                break;
            }
        }
    }

    function refresh() {
        if (!detectProc.running) {
            loading = true;
            detectProc.running = true;
        }
    }

    function dim() {
        if (!available)
            return false;
        if (_savedPercent < 0)
            _savedPercent = allPercent;
        setAllPercent(5);
        return true;
    }

    function restore() {
        if (_savedPercent >= 0) {
            const target = _savedPercent;
            _savedPercent = -1;
            setAllPercent(target);
            return true;
        }
        return false;
    }

    function setAllPercent(v) {
        if (!available)
            return;
        const clamped = Math.max(0, Math.min(100, Math.round(v)));
        percent = clamped;
        const next = [];
        for (let i = 0; i < monitors.length; i++) {
            const m = Object.assign({}, monitors[i]);
            if (m.supported)
                m.percent = clamped;
            next.push(m);
        }
        monitors = next;
        _applyAll = true;
        brightnessChanged(clamped);
        applyTimer.restart();
    }

    function setPercent(v) {
        if (isAllSelected) {
            setAllPercent(v);
            return;
        }
        if (!selectedSupported && !available)
            return;
        const clamped = Math.max(0, Math.min(100, Math.round(v)));
        percent = clamped;
        const target = selectedMonitorName;
        const next = [];
        for (let i = 0; i < monitors.length; i++) {
            const m = Object.assign({}, monitors[i]);
            if (m.name === target && m.supported)
                m.percent = clamped;
            next.push(m);
        }
        monitors = next;
        _applyAll = false;
        brightnessChanged(clamped);
        applyTimer.restart();
    }

    function step(delta) {
        setAllPercent(allPercent + delta);
    }

    Connections {
        target: Config
        function onBrightnessBackendChanged() {
            root.refresh();
        }
    }

    Timer {
        id: applyTimer
        interval: 90
        repeat: false
        onTriggered: {
            if (root.backend === "brightnessctl") {
                Quickshell.execDetached(["brightnessctl", "set", root.percent + "%"]);
            } else if (root.backend === "ddcutil") {
                if (root._applyAll) {
                    const buses = [];
                    for (let i = 0; i < root.monitors.length; i++) {
                        const m = root.monitors[i];
                        if (m.supported && m.bus)
                            buses.push(String(m.bus));
                    }
                    if (buses.length > 0) {
                        Quickshell.execDetached([
                            "bash", "-c",
                            "val=\"$1\"; shift; for b in \"$@\"; do ddcutil --bus \"$b\" --noverify setvcp 10 \"$val\" >/dev/null 2>&1 & done; wait",
                            "--", String(root.percent)
                        ].concat(buses));
                    } else {
                        Quickshell.execDetached(["ddcutil", "--noverify", "setvcp", "10", String(root.percent)]);
                    }
                } else {
                    const info = root.activeMonitorInfo;
                    if (info && info.supported && info.bus) {
                        Quickshell.execDetached(["ddcutil", "--bus", String(info.bus), "--noverify", "setvcp", "10", String(root.percent)]);
                    } else {
                        Quickshell.execDetached(["ddcutil", "--noverify", "setvcp", "10", String(root.percent)]);
                    }
                }
            }
        }
    }

    Process {
        id: detectProc
        command: ["bash", "-c",
            "pref=\"$1\"; " +
            "if [ \"$pref\" != 'ddcutil' ] && command -v brightnessctl >/dev/null 2>&1 && brightnessctl -l 2>/dev/null | grep -q backlight; then " +
            "  val=$(brightnessctl -m 2>/dev/null | awk -F, '{gsub(/%/,\"\",$4); print $4; exit}'); " +
            "  printf 'BACKEND\\tbrightnessctl\\nMON\\tBuilt-in\\t1\\t\\t%s\\tBacklight\\n' \"${val:-70}\"; exit 0; " +
            "fi; " +
            "if [ \"$pref\" != 'brightnessctl' ] && command -v ddcutil >/dev/null 2>&1; then " +
            "  printf 'BACKEND\\tddcutil\\n'; " +
            "  declare -A bus_map model_map; " +
            "  cur_bus=''; cur_conn=''; cur_model=''; " +
            "  while IFS= read -r line; do " +
            "    case \"$line\" in " +
            "      Display*) cur_bus=''; cur_conn=''; cur_model='';; " +
            "      *'I2C bus:'*) cur_bus=$(echo \"$line\" | sed -E 's/.*i2c-([0-9]+).*/\\1/');; " +
            "      *'DRM connector:'*) cur_conn=$(echo \"$line\" | sed -E 's/.*card[0-9]+-([^[:space:]]+).*/\\1/');; " +
            "      *'Monitor:'*) cur_model=$(echo \"$line\" | sed -E 's/.*Monitor:[[:space:]]*//'); " +
            "        if [ -n \"$cur_conn\" ] && [ -n \"$cur_bus\" ]; then bus_map[\"$cur_conn\"]=\"$cur_bus\"; model_map[\"$cur_conn\"]=\"$cur_model\"; fi;; " +
            "    esac; " +
            "  done < <(ddcutil detect --brief 2>/dev/null || true); " +
            "  mons=$(hyprctl monitors -j 2>/dev/null | jq -r '.[].name' 2>/dev/null || printf '%s\\n' \"${!bus_map[@]}\"); " +
            "  while IFS= read -r m; do " +
            "    [ -z \"$m\" ] && continue; " +
            "    [ \"$m\" = \"$2\" ] && continue; " +
            "    b=\"${bus_map[$m]:-}\"; " +
            "    if [ -n \"$b\" ]; then " +
            "      val=$(ddcutil --bus \"$b\" --brief getvcp 10 2>/dev/null | awk '{print $4; exit}'); " +
            "      if [ -n \"$val\" ]; then printf 'MON\\t%s\\t1\\t%s\\t%s\\t%s\\n' \"$m\" \"$b\" \"$val\" \"${model_map[$m]:-}\"; " +
            "      else printf 'MON\\t%s\\t0\\t%s\\t-1\\t%s\\n' \"$m\" \"$b\" \"${model_map[$m]:-}\"; fi; " +
            "    else " +
            "      printf 'MON\\t%s\\t0\\t\\t-1\\t\\n' \"$m\"; " +
            "    fi; " +
            "  done <<< \"$mons\"; " +
            "fi",
            "--", Config.brightnessBackend, Config.remoteOutputName
        ]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.trim().split("\n").filter(l => l.length > 0);
                const list = [];
                let foundBackend = "";
                let anySupported = false;
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].split("\t");
                    if (p[0] === "BACKEND") {
                        foundBackend = p[1] || "";
                    } else if (p[0] === "MON" && p.length >= 5) {
                        const sup = p[2] === "1";
                        const val = parseInt(p[4], 10);
                        if (sup) anySupported = true;
                        list.push({
                            name: p[1],
                            supported: sup,
                            bus: p[3] || "",
                            percent: isNaN(val) ? -1 : Math.max(0, Math.min(100, val)),
                            model: p[5] || ""
                        });
                    }
                }
                root.backend = foundBackend;
                root.monitors = list;
                root.available = anySupported;
                root.loading = false;

                if (list.length > 0) {
                    if (root.selectedMonitor !== "__all__" && !list.some(m => m.name === root.selectedMonitor)) {
                        root.selectedMonitor = list.length > 1 ? "__all__" : list[0].name;
                    }
                    if (root.selectedMonitor === "__all__" && list.length === 1) {
                        root.selectedMonitor = list[0].name;
                    }
                    if (root.isAllSelected) {
                        root.percent = root.allPercent;
                    } else {
                        const cur = root.activeMonitorInfo;
                        if (cur && cur.supported && cur.percent >= 0)
                            root.percent = cur.percent;
                    }
                }
            }
        }
        onExited: root.loading = false
    }
}
