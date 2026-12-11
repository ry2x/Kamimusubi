import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import "../../core"
import "../../services"
import "../common"

// Penpot 31 / 32 / 34 / 35 System Glance:
// - Fixed single Tray/Fcitx5 entry (opens 208px TrayPopover)
// - Divider
// - Conditional Recording row (top priority while active)
// - CPU / RAM (GB/TB with bottom-aligned small unit) / GPU (combined to 1 entry in Minimal)
// - Divider
// - Volume (retains numeric % when muted; "—" when no output device)
// - Conditional Battery (hardware-gated)
Column {
    id: root

    required property string monitorName
    property string densityMode: "regular" // "regular" | "compact" | "minimal"

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool hasSink: !!(sink && sink.audio)
    readonly property bool isMuted: hasSink && sink.audio.muted
    readonly property int volumePercent: (hasSink && !isNaN(sink.audio.volume))
        ? Math.round(sink.audio.volume * 100)
        : 0
    readonly property string sinkLabel: hasSink ? (sink.nickname || sink.description || sink.name || "Output device") : "No output device"

    readonly property var battery: UPower.displayDevice
    readonly property bool showBattery: !!(battery && battery.ready && battery.isLaptopBattery && battery.isPresent)
    readonly property int batteryPercent: showBattery ? Math.round(battery.percentage * 100) : 0
    readonly property bool batteryCharging: showBattery && (battery.state === UPowerDeviceState.Charging || battery.state === UPowerDeviceState.FullyCharged)

    readonly property bool trayNeedsAttention: {
        const items = SystemTray.items.values;
        for (let i = 0; i < items.length; i++) {
            if (items[i].status === Status.NeedsAttention)
                return true;
        }
        return false;
    }

    PwObjectTracker {
        objects: root.sink ? [root.sink] : []
    }

    width: Config.barInnerWidth
    spacing: 4

    // 1. Fixed Single Tray / Fcitx5 Entry (36x36 outer highlight, 26x26 inner badge)
    BarButton {
        height: 36
        radius: 8
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        active: ShellState.isPanelOpen("tray")
        tooltipScreen: root.monitorName
        tooltipIcon: "keyboard"
        tooltipTitle: "Fcitx5 / Tray"
        tooltipBody: {
            const count = SystemTray.items.values.length;
            const trayText = count + (count === 1 ? " tray item" : " tray items");
            if (!FcitxService.running)
                return "Fcitx5 is not running\n" + trayText;
            return (FcitxService.imName || "Fcitx5") + (FcitxService.active ? " · Japanese IME" : " · Direct input") + "\n" + trayText;
        }
        tooltipFooter: active ? "Click to close tray" : "Left-click: Tray · Right-click: Fcitx5 menu"
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                ShellState.openTrayFcitxMenu(root.monitorName);
            else
                ShellState.togglePanel("tray", root.monitorName);
        }

        // Smaller inner badge inside the 36x36 highlight area
        Rectangle {
            anchors.centerIn: parent
            width: 26
            height: 26
            radius: 6
            color: FcitxService.active ? Theme.withAlpha(Theme.accent, 0.24) : Theme.pillSurface
            border.width: 1
            border.color: FcitxService.active ? Theme.withAlpha(Theme.accent, 0.55) : Theme.border

            Text {
                visible: FcitxService.running && FcitxService.glyph.length > 0
                anchors.centerIn: parent
                text: FcitxService.glyph
                font.family: Theme.fontJp
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: FcitxService.active ? Theme.accentSubtle : Theme.fg
            }

            LucideIcon {
                visible: !FcitxService.running || FcitxService.glyph.length === 0
                anchors.centerIn: parent
                name: "keyboard"
                size: 14
                color: Theme.fgMuted
            }
        }

        Rectangle {
            visible: root.trayNeedsAttention
            width: 5
            height: 5
            radius: 2.5
            color: Theme.accent
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 4
            anchors.rightMargin: 4
        }
    }

    // Divider after Tray
    Rectangle {
        width: 24
        height: 1
        color: Theme.border
        anchors.horizontalCenter: parent.horizontalCenter
    }

    // 2. Conditional Recording Entry (Penpot 31 / 32 / 34: priority row when recording)
    BarButton {
        visible: CaptureService.recording
        height: 36
        radius: 8
        showActiveBar: false
        tooltipScreen: root.monitorName
        tooltipIcon: "video"
        tooltipTitle: "Recording"
        tooltipBody: "Elapsed " + CaptureService.elapsedText
        tooltipFooter: "Click to stop recording"
        onClicked: CaptureService.stopRecord()

        Column {
            anchors.centerIn: parent
            spacing: 2

            LucideIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "circle-dot"
                size: 15
                color: Theme.criticalFg
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: CaptureService.elapsedText
                font.family: Theme.fontUi
                font.pixelSize: 10
                font.weight: Font.DemiBold
                color: Theme.criticalFg
            }
        }
    }

    // 3a. Combined Resource Glance in Minimal mode (<560px, Penpot 34)
    BarButton {
        visible: root.densityMode === "minimal"
        height: 36
        radius: 8
        tooltipScreen: root.monitorName
        tooltipIcon: "activity"
        tooltipTitle: "Resources"
        tooltipBody: "CPU " + (SystemMetrics.cpuReady ? (SystemMetrics.cpuPercent + "%") : "…")
            + " · RAM " + (SystemMetrics.ramReady ? (SystemMetrics.ramValueText + SystemMetrics.ramUnitText) : "…")
            + (SystemMetrics.hasGpu ? (" · GPU " + SystemMetrics.gpuPercent + "%") : "")
        tooltipFooter: "Click for details"
        onClicked: ShellState.openControlCenterSubpage("resources", root.monitorName)

        LucideIcon {
            anchors.centerIn: parent
            name: "activity"
            size: 16
            color: Theme.fg
        }
    }

    // 3b. CPU (Regular & Compact)
    BarButton {
        visible: root.densityMode !== "minimal"
        height: 36
        radius: 8
        tooltipScreen: root.monitorName
        tooltipIcon: "cpu"
        tooltipTitle: "CPU"
        tooltipBody: SystemMetrics.cpuReady
            ? ("Usage " + SystemMetrics.cpuPercent + "%" + (SystemMetrics.cpuTempC >= 0 ? (" · " + SystemMetrics.cpuTempC + "°C") : "") + "\nUpdated " + SystemMetrics.lastUpdatedText)
            : "Loading metrics…"
        tooltipFooter: "Click for details"
        onClicked: ShellState.openControlCenterSubpage("resources", root.monitorName)

        Column {
            anchors.centerIn: parent
            spacing: 2

            LucideIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "cpu"
                size: 16
                color: Theme.fgMuted
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: SystemMetrics.cpuReady ? (SystemMetrics.cpuPercent + "%") : "…"
                font.family: Theme.fontUi
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: Theme.fg
            }
        }
    }

    // 3c. RAM — 2-line layout with full-size 16px icon & 11px value (max 3 digits) + 8px GB/TB unit
    BarButton {
        visible: root.densityMode !== "minimal"
        height: 44
        radius: 8
        tooltipScreen: root.monitorName
        tooltipIcon: "memory-stick"
        tooltipTitle: "RAM"
        tooltipBody: SystemMetrics.ramReady
            ? (SystemMetrics.ramUsedGb.toFixed(2) + " / " + SystemMetrics.ramTotalGb.toFixed(1) + " GB (" + SystemMetrics.ramPercent + "%)")
            : "Loading metrics…"
        tooltipFooter: "Click for details"
        onClicked: ShellState.openControlCenterSubpage("resources", root.monitorName)

        Column {
            anchors.centerIn: parent
            spacing: 1

            LucideIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "memory-stick"
                size: 16
                color: Theme.fgMuted
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: SystemMetrics.ramReady ? SystemMetrics.ramValueText : "…"
                font.family: Theme.fontUi
                font.pixelSize: 11
                font.weight: Font.DemiBold
                lineHeight: 0.95
                color: Theme.fg
            }

            Text {
                visible: SystemMetrics.ramReady
                anchors.horizontalCenter: parent.horizontalCenter
                text: SystemMetrics.ramUnitText
                font.family: Theme.fontUi
                font.pixelSize: 8
                font.weight: Font.Medium
                lineHeight: 0.9
                color: Theme.fgMuted
            }
        }
    }

    // 3d. GPU (Regular & Compact)
    BarButton {
        visible: root.densityMode !== "minimal" && SystemMetrics.hasGpu
        height: 36
        radius: 8
        tooltipScreen: root.monitorName
        tooltipIcon: "gpu"
        tooltipTitle: "GPU"
        tooltipBody: "Usage " + SystemMetrics.gpuPercent + "%" + (SystemMetrics.gpuTempC >= 0 ? (" · " + SystemMetrics.gpuTempC + "°C") : "")
        tooltipFooter: "Click for details"
        onClicked: ShellState.openControlCenterSubpage("resources", root.monitorName)

        Column {
            anchors.centerIn: parent
            spacing: 2

            LucideIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "gpu"
                size: 16
                color: Theme.fgMuted
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: SystemMetrics.gpuPercent + "%"
                font.family: Theme.fontUi
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: Theme.fg
            }
        }
    }

    // Divider before Volume
    Rectangle {
        width: 24
        height: 1
        color: Theme.border
        anchors.horizontalCenter: parent.horizontalCenter
    }

    // 4. Volume (Penpot 31 / 32: keep numeric % when muted; "—" when no output device)
    BarButton {
        height: 36
        radius: 8
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        tooltipScreen: root.monitorName
        tooltipIcon: (!root.hasSink || root.isMuted || root.volumePercent === 0)
            ? "volume-x"
            : (root.volumePercent < 40 ? "volume-1" : "volume-2")
        tooltipTitle: "Volume"
        tooltipBody: root.hasSink
            ? (root.volumePercent + "% · " + (root.isMuted ? "Muted" : "Active") + "\n" + root.sinkLabel)
            : "No output device"
        tooltipFooter: root.hasSink ? "Click to mute · Scroll to adjust" : "Click for sound settings"

        onClicked: mouse => {
            if (mouse.button === Qt.RightButton || !root.hasSink) {
                ShellState.openControlCenterSubpage("audio", root.monitorName);
                return;
            }
            root.sink.audio.muted = !root.sink.audio.muted;
            ShellState.showVolumeOsd(root.sink.audio.volume, root.sink.audio.muted);
        }

        onWheelScrolled: wheel => {
            if (!root.hasSink)
                return;
            const step = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
            const nextVol = Math.max(0.0, Math.min(1.5, root.sink.audio.volume + step));
            root.sink.audio.volume = nextVol;
            if (step > 0 && root.sink.audio.muted)
                root.sink.audio.muted = false;
            ShellState.showVolumeOsd(nextVol, root.sink.audio.muted);
        }

        Column {
            anchors.centerIn: parent
            spacing: 2

            LucideIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: !root.hasSink || root.isMuted || root.volumePercent === 0
                    ? "volume-x"
                    : (root.volumePercent < 40 ? "volume-1" : "volume-2")
                size: 16
                color: (!root.hasSink || root.isMuted) ? Theme.fgMuted : Theme.fg
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.hasSink ? (root.volumePercent + "%") : "—"
                font.family: Theme.fontUi
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: (!root.hasSink || root.isMuted) ? Theme.fgMuted : Theme.fg
            }
        }
    }

    // 5. Optional Battery (hardware-gated per Penpot 32 / 41 / 42)
    BarButton {
        visible: BatteryService.hasBattery
        height: 36
        radius: 8
        tooltipScreen: root.monitorName
        tooltipIcon: BatteryService.iconName
        tooltipTitle: "Battery"
        tooltipBody: BatteryService.percentText + " · " + BatteryService.stateLabel
            + (BatteryService.remainingTimeText ? ("\n" + BatteryService.remainingTimeText + " remaining") : "")
        tooltipFooter: "Click for details"
        onClicked: ShellState.openControlCenterSubpage("battery", root.monitorName)

        Column {
            anchors.centerIn: parent
            spacing: 2

            LucideIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: BatteryService.iconName
                size: 16
                color: BatteryService.isLow ? Theme.criticalFg : Theme.fg
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: BatteryService.percentText
                font.family: Theme.fontUi
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: BatteryService.isLow ? Theme.criticalFg : Theme.fg
            }
        }
    }
}
