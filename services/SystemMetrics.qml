pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: root

    property bool cpuReady: false
    property bool ramReady: false
    property int cpuPercent: 0
    property int ramPercent: 0
    property real ramUsedGb: 0
    property real ramTotalGb: 0
    property string ramValueText: "…"
    property string ramUnitText: ""
    property int gpuPercent: 0
    property bool hasGpu: false
    property int cpuTempC: -1
    property int gpuTempC: -1
    property string _cpuTempPath: ""
    property string _gpuTempPath: ""
    property string uptimeText: ""
    property string lastUpdatedText: ""
    readonly property string username: Quickshell.env("USER") || "user"

    property double _prevTotal: 0
    property double _prevIdle: 0
    property int _gpu0: -1
    property int _gpu1: -1

    function _parseCpu(raw) {
        if (!raw)
            return;
        const firstLine = raw.split("\n")[0];
        if (!firstLine || !firstLine.startsWith("cpu "))
            return;
        const parts = firstLine.trim().split(/\s+/).slice(1).map(Number);
        if (parts.length < 4)
            return;
        const idle = (parts[3] || 0) + (parts[4] || 0);
        let total = 0;
        for (let i = 0; i < parts.length; i++)
            total += (parts[i] || 0);
        if (_prevTotal > 0 && total > _prevTotal) {
            const dTotal = total - _prevTotal;
            const dIdle = idle - _prevIdle;
            cpuPercent = Math.max(0, Math.min(100, Math.round(((dTotal - dIdle) / dTotal) * 100)));
            cpuReady = true;
            lastUpdatedText = Qt.formatDateTime(new Date(), "HH:mm:ss");
        }
        _prevTotal = total;
        _prevIdle = idle;
    }

    function _parseMem(raw) {
        if (!raw)
            return;
        let totalKb = 0;
        let availKb = 0;
        const lines = raw.split("\n");
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            if (line.startsWith("MemTotal:"))
                totalKb = parseInt(line.replace(/[^0-9]/g, ""), 10) || 0;
            else if (line.startsWith("MemAvailable:"))
                availKb = parseInt(line.replace(/[^0-9]/g, ""), 10) || 0;
            if (totalKb > 0 && availKb > 0)
                break;
        }
        if (totalKb > 0) {
            const usedKb = Math.max(0, totalKb - availKb);
            ramPercent = Math.max(0, Math.min(100, Math.round((usedKb / totalKb) * 100)));
            ramUsedGb = usedKb / (1024 * 1024);
            ramTotalGb = totalKb / (1024 * 1024);
            if (ramUsedGb >= 1000) {
                ramValueText = (ramUsedGb / 1024).toFixed(1);
                ramUnitText = "TB";
            } else if (ramUsedGb >= 100) {
                ramValueText = String(Math.round(ramUsedGb));
                ramUnitText = "GB";
            } else {
                ramValueText = ramUsedGb.toFixed(1);
                ramUnitText = "GB";
            }
            ramReady = true;
        }
    }

    function _parseUptime(raw) {
        if (!raw)
            return;
        const secs = Math.floor(parseFloat(raw.trim().split(/\s+/)[0]) || 0);
        const days = Math.floor(secs / 86400);
        const hrs = Math.floor((secs % 86400) / 3600);
        const mins = Math.floor((secs % 3600) / 60);
        const parts = [];
        if (days > 0) parts.push(days + (days === 1 ? " day" : " days"));
        if (hrs > 0) parts.push(hrs + (hrs === 1 ? " hour" : " hours"));
        parts.push(mins + (mins === 1 ? " minute" : " minutes"));
        uptimeText = "Uptime: " + parts.join(", ");
    }

    function _updateGpu() {
        const vals = [];
        if (_gpu0 >= 0) vals.push(_gpu0);
        if (_gpu1 >= 0) vals.push(_gpu1);
        hasGpu = vals.length > 0;
        if (hasGpu)
            gpuPercent = Math.max.apply(null, vals);
    }

    FileView {
        id: statFile
        path: "/proc/stat"
        onLoaded: root._parseCpu(text())
    }

    FileView {
        id: memFile
        path: "/proc/meminfo"
        onLoaded: root._parseMem(text())
    }

    FileView {
        id: uptimeFile
        path: "/proc/uptime"
        onLoaded: root._parseUptime(text())
    }

    FileView {
        id: gpu0File
        path: "/sys/class/drm/card0/device/gpu_busy_percent"
        printErrors: false
        onLoaded: {
            const v = parseInt(text().trim(), 10);
            root._gpu0 = isNaN(v) ? -1 : Math.max(0, Math.min(100, v));
            root._updateGpu();
        }
        onLoadFailed: {
            root._gpu0 = -1;
            root._updateGpu();
        }
    }

    FileView {
        id: gpu1File
        path: "/sys/class/drm/card1/device/gpu_busy_percent"
        printErrors: false
        onLoaded: {
            const v = parseInt(text().trim(), 10);
            root._gpu1 = isNaN(v) ? -1 : Math.max(0, Math.min(100, v));
            root._updateGpu();
        }
        onLoadFailed: {
            root._gpu1 = -1;
            root._updateGpu();
        }
    }

    FileView {
        id: cpuTempFile
        path: root._cpuTempPath
        printErrors: false
        onLoaded: {
            const v = parseInt(text().trim(), 10);
            root.cpuTempC = isNaN(v) ? -1 : Math.round(v / 1000);
        }
        onLoadFailed: root.cpuTempC = -1
    }

    FileView {
        id: gpuTempFile
        path: root._gpuTempPath
        printErrors: false
        onLoaded: {
            const v = parseInt(text().trim(), 10);
            root.gpuTempC = isNaN(v) ? -1 : Math.round(v / 1000);
        }
        onLoadFailed: root.gpuTempC = -1
    }

    // One-shot hwmon sensor path discovery (zero polling subprocesses after startup)
    Process {
        id: sensorPathProc
        running: true
        command: ["bash", "-c",
            "cpu_p=''; " +
            "for d in /sys/class/hwmon/hwmon*; do " +
            "  n=$(cat \"$d/name\" 2>/dev/null); " +
            "  case \"$n\" in k10temp|coretemp|zenpower|cpu_thermal) " +
            "    [ -r \"$d/temp1_input\" ] && { cpu_p=\"$d/temp1_input\"; break; };; " +
            "  esac; " +
            "done; " +
            "gpu_p=''; best_tot=0; best_c=''; " +
            "for c in /sys/class/drm/card[0-9]; do " +
            "  [ -r \"$c/device/mem_info_vram_total\" ] || continue; " +
            "  vt=$(cat \"$c/device/mem_info_vram_total\" 2>/dev/null || echo 0); " +
            "  if [ \"${vt:-0}\" -gt \"$best_tot\" ]; then best_tot=\"$vt\"; best_c=\"$c\"; fi; " +
            "done; " +
            "if [ -n \"$best_c\" ]; then " +
            "  for h in \"$best_c\"/device/hwmon/hwmon*/temp1_input; do " +
            "    [ -r \"$h\" ] && { gpu_p=\"$h\"; break; }; " +
            "  done; " +
            "fi; " +
            "printf 'CPU\\t%s\\nGPU\\t%s\\n' \"$cpu_p\" \"$gpu_p\""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.trim().split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].split("\t");
                    if (p[0] === "CPU" && p[1])
                        root._cpuTempPath = p[1];
                    else if (p[0] === "GPU" && p[1])
                        root._gpuTempPath = p[1];
                }
                if (root._cpuTempPath) cpuTempFile.reload();
                if (root._gpuTempPath) gpuTempFile.reload();
            }
        }
    }

    function refresh() {
        statFile.reload();
        memFile.reload();
        uptimeFile.reload();
        gpu0File.reload();
        gpu1File.reload();
        if (_cpuTempPath.length > 0)
            cpuTempFile.reload();
        if (_gpuTempPath.length > 0)
            gpuTempFile.reload();
    }

    Timer {
        interval: Config.metricsIntervalMs
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
