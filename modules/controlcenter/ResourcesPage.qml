pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "../../core"
import "../../services"
import "../common"

// Penpot 39 / Resources Subpage (On-demand hardware telemetry: CPU temp & load, RAM/Swap, GPU VRAM & temp, Storage, Top Processes, Mission Center)
Column {
    id: root

    signal back

    property string procSort: "cpu" // "cpu" | "mem"
    property int cpuTempC: -1
    property string loadAvgText: ""
    property real swapUsedGb: 0
    property real swapTotalGb: 0
    property real vramUsedGb: 0
    property real vramTotalGb: 0
    property int gpuTempC: -1
    property var disks: []        // [{ mount, usedGb, totalGb, pct }]
    property var topCpuProcs: []  // [{ name, value }]
    property var topMemProcs: []  // [{ name, value }]
    property bool samplingDetails: detailProc.running

    readonly property var activeProcs: procSort === "mem" ? topMemProcs : topCpuProcs
    readonly property int vramPercent: vramTotalGb > 0 ? Math.max(0, Math.min(100, Math.round((vramUsedGb / vramTotalGb) * 100))) : 0
    readonly property int swapPercent: swapTotalGb > 0 ? Math.max(0, Math.min(100, Math.round((swapUsedGb / swapTotalGb) * 100))) : 0

    function refreshAll() {
        SystemMetrics.refresh();
        if (!detailProc.running)
            detailProc.running = true;
    }

    onVisibleChanged: {
        if (visible)
            refreshAll();
    }

    Component.onCompleted: {
        if (visible)
            refreshAll();
    }

    Timer {
        interval: 3000
        running: root.visible
        repeat: true
        onTriggered: {
            if (!detailProc.running)
                detailProc.running = true;
        }
    }

    Process {
        id: detailProc
        running: false
        command: ["bash", "-c",
            // 1. CPU Temp (k10temp / coretemp / zenpower)
            "cpu_t=-1; " + "for d in /sys/class/hwmon/hwmon*; do " + "  n=$(cat \"$d/name\" 2>/dev/null); " + "  case \"$n\" in k10temp|coretemp|zenpower|cpu_thermal) " + "    v=$(cat \"$d/temp1_input\" 2>/dev/null); [ -n \"$v\" ] && { cpu_t=$((v / 1000)); break; };; " + "  esac; " + "done; " + "printf 'CPUTEMP\\t%s\\n' \"$cpu_t\"; " +
            // 2. Load avg
            "read -r l1 l5 l15 _ < /proc/loadavg 2>/dev/null && printf 'LOAD\\t%s / %s / %s\\n' \"$l1\" \"$l5\" \"$l15\"; " +
            // 3. Swap from /proc/meminfo
            "awk '/^SwapTotal:/{t=$2} /^SwapFree:/{f=$2} END{printf \"SWAP\\t%d\\t%d\\n\", (t-f), t}' /proc/meminfo 2>/dev/null; " +
            // 4. Primary dGPU (largest VRAM DRM card) VRAM + Temp
            "best_c=''; best_tot=0; " + "for c in /sys/class/drm/card[0-9]; do " + "  [ -r \"$c/device/mem_info_vram_total\" ] || continue; " + "  vt=$(cat \"$c/device/mem_info_vram_total\" 2>/dev/null || echo 0); " + "  if [ \"${vt:-0}\" -gt \"$best_tot\" ]; then best_tot=\"$vt\"; best_c=\"$c\"; fi; " + "done; " + "if [ -n \"$best_c\" ]; then " + "  vu=$(cat \"$best_c/device/mem_info_vram_used\" 2>/dev/null || echo 0); " + "  gt=-1; " + "  for h in \"$best_c\"/device/hwmon/hwmon*/temp1_input; do " + "    [ -r \"$h\" ] && { gv=$(cat \"$h\" 2>/dev/null); [ -n \"$gv\" ] && gt=$((gv / 1000)); break; }; " + "  done; " + "  printf 'GPU\\t%s\\t%s\\t%s\\n' \"$vu\" \"$best_tot\" \"$gt\"; " + "fi; " +
            // 5. Real storage mounts (exclude /boot, /efi, pseudo filesystems)
            "df -B1 -x tmpfs -x devtmpfs -x efivarfs -x squashfs -x overlay --output=target,used,size,pcent 2>/dev/null | tail -n +2 | " + "while read -r m u s p; do " + "  case \"$m\" in /boot|/boot/*|/efi|/run|/run/*|/dev|/dev/*|/sys|/sys/*|/proc|/proc/*) continue;; esac; " + "  p=${p%%%}; printf 'DISK\\t%s\\t%s\\t%s\\t%s\\n' \"$m\" \"$u\" \"$s\" \"$p\"; " + "done; " +
            // 6. Top 5 CPU & Top 5 RAM processes (numeric column first so spaces in comm like "Isolated Web Co" stay intact)
            "ps -eo pcpu=,comm= --sort=-pcpu 2>/dev/null | awk '{pct=$1; $1=\"\"; sub(/^[ \\t]+/, \"\"); if ($0!=\"ps\" && $0!=\"bash\" && $0!=\"awk\"){printf \"PCPU\\t%s\\t%s\\n\", $0, pct; if (++c>=5) exit}}'; " + "ps -eo rss=,comm= --sort=-rss 2>/dev/null | awk '{rss=$1; $1=\"\"; sub(/^[ \\t]+/, \"\"); if ($0!=\"ps\" && $0!=\"bash\" && $0!=\"awk\"){printf \"PMEM\\t%s\\t%s\\n\", $0, rss; if (++c>=5) exit}}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.trim().split("\n").filter(l => l.length > 0);
                const nextDisks = [];
                const nextCpu = [];
                const nextMem = [];
                const seenMounts = {};
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].split("\t");
                    if (p[0] === "CPUTEMP" && p.length >= 2) {
                        const t = parseInt(p[1], 10);
                        root.cpuTempC = isNaN(t) ? -1 : t;
                    } else if (p[0] === "LOAD" && p.length >= 2) {
                        root.loadAvgText = p[1];
                    } else if (p[0] === "SWAP" && p.length >= 3) {
                        const usedKb = parseInt(p[1], 10) || 0;
                        const totKb = parseInt(p[2], 10) || 0;
                        root.swapUsedGb = usedKb / (1024 * 1024);
                        root.swapTotalGb = totKb / (1024 * 1024);
                    } else if (p[0] === "GPU" && p.length >= 4) {
                        const vu = parseFloat(p[1]) || 0;
                        const vt = parseFloat(p[2]) || 0;
                        const gt = parseInt(p[3], 10);
                        root.vramUsedGb = vu / (1024 * 1024 * 1024);
                        root.vramTotalGb = vt / (1024 * 1024 * 1024);
                        root.gpuTempC = isNaN(gt) ? -1 : gt;
                    } else if (p[0] === "DISK" && p.length >= 5) {
                        if (!seenMounts[p[1]]) {
                            seenMounts[p[1]] = true;
                            nextDisks.push({
                                mount: p[1],
                                usedGb: (parseFloat(p[2]) || 0) / (1024 * 1024 * 1024),
                                totalGb: (parseFloat(p[3]) || 0) / (1024 * 1024 * 1024),
                                pct: parseInt(p[4], 10) || 0
                            });
                        }
                    } else if (p[0] === "PCPU" && p.length >= 3) {
                        nextCpu.push({
                            name: p[1],
                            value: p[2] + "%"
                        });
                    } else if (p[0] === "PMEM" && p.length >= 3) {
                        const rssGb = (parseFloat(p[2]) || 0) / (1024 * 1024);
                        const label = rssGb >= 10 ? (rssGb.toFixed(1) + " GB") : (rssGb.toFixed(2) + " GB");
                        nextMem.push({
                            name: p[1],
                            value: label
                        });
                    }
                }
                root.disks = nextDisks.slice(0, 4);
                root.topCpuProcs = nextCpu;
                root.topMemProcs = nextMem;
            }
        }
    }

    spacing: 10

    // Header
    Row {
        width: parent.width
        spacing: 10

        IconButton {
            iconName: "chevron-left"
            onClicked: root.back()
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 92
            Text {
                text: "Resources"
                font.family: Theme.fontJp
                font.pixelSize: 19
                font.weight: Font.DemiBold
                color: Theme.fg
            }
            Text {
                text: SystemMetrics.lastUpdatedText ? ("Updated " + SystemMetrics.lastUpdatedText) : "Sampling…"
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fgMuted
            }
        }

        IconButton {
            iconName: "refresh-cw"
            iconSize: 15
            onClicked: root.refreshAll()
        }
    }

    // Hardware Telemetry Card (CPU + Load/Temp, RAM + Swap, GPU + VRAM/Temp)
    Rectangle {
        width: parent.width
        height: hwCol.implicitHeight + 24
        radius: 14
        color: Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Column {
            id: hwCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 12

            // CPU
            Column {
                width: parent.width
                spacing: 5

                Item {
                    width: parent.width
                    height: 18

                    Row {
                        anchors.left: parent.left
                        spacing: 6
                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "cpu"
                            size: 14
                            color: Theme.fgMuted
                        }
                        Text {
                            text: "CPU"
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }
                        Rectangle {
                            readonly property int tempVal: SystemMetrics.cpuTempC >= 0 ? SystemMetrics.cpuTempC : root.cpuTempC
                            visible: tempVal >= 0
                            anchors.verticalCenter: parent.verticalCenter
                            width: cpuTempLbl.implicitWidth + 12
                            height: 18
                            radius: 6
                            color: tempVal >= 80 ? Theme.withAlpha(Theme.danger, 0.22) : Theme.bgElevated

                            Text {
                                id: cpuTempLbl
                                anchors.centerIn: parent
                                text: parent.tempVal + "°C"
                                font.family: Theme.fontUi
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: parent.tempVal >= 80 ? Theme.criticalFg : Theme.accentSubtle
                            }
                        }
                    }

                    Text {
                        anchors.right: parent.right
                        text: SystemMetrics.cpuReady ? (SystemMetrics.cpuPercent + "%") : "—"
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: SystemMetrics.cpuPercent >= 85 ? Theme.criticalFg : Theme.fg
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 6
                    radius: 3
                    color: Theme.track
                    Rectangle {
                        width: Math.round(parent.width * Math.max(0, Math.min(1, SystemMetrics.cpuPercent / 100.0)))
                        height: parent.height
                        radius: 3
                        color: SystemMetrics.cpuPercent >= 85 ? Theme.danger : Theme.accent
                        Behavior on width {
                            NumberAnimation {
                                duration: 220
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                Text {
                    visible: root.loadAvgText.length > 0
                    text: "Load avg: " + root.loadAvgText
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                    color: Theme.fgMuted
                }
            }

            // RAM + Swap
            Column {
                width: parent.width
                spacing: 5

                Item {
                    width: parent.width
                    height: 18

                    Row {
                        anchors.left: parent.left
                        spacing: 6
                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "memory-stick"
                            size: 14
                            color: Theme.fgMuted
                        }
                        Text {
                            text: "Memory"
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }
                    }

                    Text {
                        anchors.right: parent.right
                        text: SystemMetrics.ramReady ? (SystemMetrics.ramUsedGb.toFixed(1) + " / " + SystemMetrics.ramTotalGb.toFixed(1) + " GB") : "—"
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: SystemMetrics.ramPercent >= 85 ? Theme.criticalFg : Theme.fg
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 6
                    radius: 3
                    color: Theme.track
                    Rectangle {
                        width: Math.round(parent.width * Math.max(0, Math.min(1, SystemMetrics.ramPercent / 100.0)))
                        height: parent.height
                        radius: 3
                        color: SystemMetrics.ramPercent >= 85 ? Theme.danger : Theme.accent
                        Behavior on width {
                            NumberAnimation {
                                duration: 220
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                Text {
                    text: root.swapTotalGb > 0 ? ("Swap: " + root.swapUsedGb.toFixed(1) + " / " + root.swapTotalGb.toFixed(1) + " GB (" + root.swapPercent + "%)") : "Swap: Disabled"
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                    color: Theme.fgMuted
                }
            }

            // GPU + VRAM + Temp
            Column {
                visible: SystemMetrics.hasGpu || root.vramTotalGb > 0
                width: parent.width
                spacing: 5

                Item {
                    width: parent.width
                    height: 18

                    Row {
                        anchors.left: parent.left
                        spacing: 6
                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "gpu"
                            size: 14
                            color: Theme.fgMuted
                        }
                        Text {
                            text: "GPU"
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }
                        Rectangle {
                            readonly property int tempVal: SystemMetrics.gpuTempC >= 0 ? SystemMetrics.gpuTempC : root.gpuTempC
                            visible: tempVal >= 0
                            anchors.verticalCenter: parent.verticalCenter
                            width: gpuTempLbl.implicitWidth + 12
                            height: 18
                            radius: 6
                            color: tempVal >= 85 ? Theme.withAlpha(Theme.danger, 0.22) : Theme.bgElevated

                            Text {
                                id: gpuTempLbl
                                anchors.centerIn: parent
                                text: parent.tempVal + "°C"
                                font.family: Theme.fontUi
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: parent.tempVal >= 85 ? Theme.criticalFg : Theme.accentSubtle
                            }
                        }
                    }

                    Text {
                        anchors.right: parent.right
                        text: SystemMetrics.gpuPercent + "%"
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: SystemMetrics.gpuPercent >= 85 ? Theme.criticalFg : Theme.fg
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 6
                    radius: 3
                    color: Theme.track
                    Rectangle {
                        width: Math.round(parent.width * Math.max(0, Math.min(1, SystemMetrics.gpuPercent / 100.0)))
                        height: parent.height
                        radius: 3
                        color: SystemMetrics.gpuPercent >= 85 ? Theme.danger : Theme.accent
                        Behavior on width {
                            NumberAnimation {
                                duration: 220
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                // VRAM sub-bar
                Item {
                    visible: root.vramTotalGb > 0
                    width: parent.width
                    height: 15
                    Text {
                        anchors.left: parent.left
                        text: "VRAM"
                        font.family: Theme.fontUi
                        font.pixelSize: 11
                        color: Theme.fgMuted
                    }
                    Text {
                        anchors.right: parent.right
                        text: root.vramUsedGb.toFixed(1) + " / " + root.vramTotalGb.toFixed(1) + " GB (" + root.vramPercent + "%)"
                        font.family: Theme.fontUi
                        font.pixelSize: 11
                        color: root.vramPercent >= 85 ? Theme.criticalFg : Theme.fgMuted
                    }
                }

                Rectangle {
                    visible: root.vramTotalGb > 0
                    width: parent.width
                    height: 4
                    radius: 2
                    color: Theme.track
                    Rectangle {
                        width: Math.round(parent.width * Math.max(0, Math.min(1, root.vramPercent / 100.0)))
                        height: parent.height
                        radius: 2
                        color: root.vramPercent >= 85 ? Theme.danger : Theme.accentSubtle
                        Behavior on width {
                            NumberAnimation {
                                duration: 220
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            }
        }
    }

    // Storage Card
    Rectangle {
        visible: root.disks.length > 0
        width: parent.width
        height: diskCol.implicitHeight + 24
        radius: 14
        color: Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Column {
            id: diskCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 8

            Row {
                spacing: 6
                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "hard-drive"
                    size: 14
                    color: Theme.fgMuted
                }
                Text {
                    text: "Storage"
                    font.family: Theme.fontUi
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }
            }

            Repeater {
                model: root.disks

                delegate: Column {
                    id: diskItem
                    required property var modelData
                    width: diskCol.width
                    spacing: 4

                    Item {
                        width: parent.width
                        height: 16
                        Text {
                            anchors.left: parent.left
                            width: parent.width - 130
                            elide: Text.ElideRight
                            text: diskItem.modelData.mount
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Theme.fg
                        }
                        Text {
                            anchors.right: parent.right
                            text: Math.round(diskItem.modelData.usedGb) + " / " + Math.round(diskItem.modelData.totalGb) + " GB (" + diskItem.modelData.pct + "%)"
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                            color: diskItem.modelData.pct >= 85 ? Theme.criticalFg : Theme.fgMuted
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 5
                        radius: 2.5
                        color: Theme.track
                        Rectangle {
                            width: Math.round(parent.width * Math.max(0, Math.min(1, diskItem.modelData.pct / 100.0)))
                            height: parent.height
                            radius: 2.5
                            color: diskItem.modelData.pct >= 85 ? Theme.danger : Theme.accent
                        }
                    }
                }
            }
        }
    }

    // Top Processes Card (CPU / RAM switcher)
    Rectangle {
        visible: root.topCpuProcs.length > 0 || root.topMemProcs.length > 0
        width: parent.width
        height: procCol.implicitHeight + 24
        radius: 14
        color: Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Column {
            id: procCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 6

            Item {
                width: parent.width
                height: 24

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    LucideIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "activity"
                        size: 14
                        color: Theme.fgMuted
                    }
                    Text {
                        text: "Top processes"
                        font.family: Theme.fontUi
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }
                }

                // CPU / RAM segmented pill
                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 88
                    height: 24
                    radius: 7
                    color: Theme.bgElevated

                    Row {
                        anchors.fill: parent
                        anchors.margins: 2
                        spacing: 2

                        Repeater {
                            model: [
                                {
                                    id: "cpu",
                                    label: "CPU"
                                },
                                {
                                    id: "mem",
                                    label: "RAM"
                                }
                            ]
                            delegate: Rectangle {
                                id: sortOption
                                required property var modelData
                                readonly property bool sel: root.procSort === modelData.id
                                width: 41
                                height: 20
                                radius: 5
                                color: sel ? Theme.activeSurface : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: sortOption.modelData.label
                                    font.family: Theme.fontUi
                                    font.pixelSize: 10
                                    font.weight: sortOption.sel ? Font.DemiBold : Font.Normal
                                    color: sortOption.sel ? Theme.accentSubtle : Theme.fgMuted
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.procSort = sortOption.modelData.id
                                }
                            }
                        }
                    }
                }
            }

            Repeater {
                model: root.activeProcs

                delegate: Item {
                    id: processRow
                    required property var modelData
                    width: procCol.width
                    height: 20

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 72
                        elide: Text.ElideRight
                        text: processRow.modelData.name
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        color: Theme.fg
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: processRow.modelData.value
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.fgMuted
                    }
                }
            }
        }
    }

    // Open External System Monitor (Mission Center / configured app)
    Rectangle {
        width: parent.width
        height: 44
        radius: 12
        color: monAppMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Row {
            anchors.centerIn: parent
            spacing: 8
            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: "activity"
                size: 15
                color: Theme.accentSubtle
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Open System Monitor"
                font.family: Theme.fontJp
                font.pixelSize: 13
                font.weight: Font.Medium
                color: Theme.fg
            }
            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: "external-link"
                size: 13
                color: Theme.fgMuted
            }
        }

        MouseArea {
            id: monAppMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                ShellState.closePanels();
                Config.launchCommand(Config.appSystemMonitor);
            }
        }
    }
}
