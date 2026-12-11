import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "../../core"
import "../common"

// Penpot 38 / 40 / 47 Sound Devices & Microphone States (triggers floating AudioDevicePopup)
Column {
    id: root

    property string openPopupMode: "" // "" | "output" | "input"

    signal back()
    signal requestDevicePopup(string mode, real triggerBottomY)

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool hasSink: !!(sink && sink.audio)
    readonly property bool sinkMuted: hasSink && sink.audio.muted
    readonly property real sinkVol: (hasSink && !isNaN(sink.audio.volume)) ? sink.audio.volume : 0

    readonly property var source: Pipewire.defaultAudioSource
    readonly property bool hasSource: !!(source && source.audio)
    readonly property bool sourceMuted: hasSource && source.audio.muted
    readonly property real sourceVol: (hasSource && !isNaN(source.audio.volume)) ? source.audio.volume : 0

    function _devLabel(n) {
        return n ? (n.nickname || n.description || n.name || "Unknown") : "";
    }

    function _devBus(n, isInput) {
        const raw = ((n && n.name) || "").toLowerCase();
        const desc = ((n && n.description) || "").toLowerCase();
        if (raw.indexOf("bluez") >= 0 || desc.indexOf("bluetooth") >= 0)
            return isInput ? "Bluetooth · Headset" : "Bluetooth · Headphones";
        if (raw.indexOf("usb") >= 0 || desc.indexOf("usb") >= 0)
            return isInput ? "USB · Microphone" : "USB · Audio";
        if (raw.indexOf("hdmi") >= 0 || desc.indexOf("hdmi") >= 0 || desc.indexOf("displayport") >= 0)
            return "HDMI / DP · Monitor";
        if (raw.indexOf("virtual") >= 0 || raw.indexOf("null") >= 0)
            return isInput ? "Virtual input" : "Virtual output";
        return isInput ? "Built-in · Microphone" : "Built-in · Speakers";
    }

    readonly property int sinkCount: {
        let c = 0;
        const nodes = Pipewire.nodes.values;
        for (let i = 0; i < nodes.length; i++) {
            const n = nodes[i];
            if (n && n.audio && n.isSink && !n.isStream)
                c++;
        }
        return c;
    }

    readonly property int sourceCount: {
        let c = 0;
        const nodes = Pipewire.nodes.values;
        for (let i = 0; i < nodes.length; i++) {
            const n = nodes[i];
            if (n && n.audio && !n.isSink && !n.isStream && (n.name || "").toLowerCase().indexOf(".monitor") < 0)
                c++;
        }
        return c;
    }

    PwObjectTracker {
        objects: [root.sink, root.source].filter(o => !!o)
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
            Text {
                text: "Sound"
                font.family: Theme.fontUi
                font.pixelSize: 19
                font.weight: Font.DemiBold
                color: Theme.fg
            }
            Text {
                text: "Configure output and microphone"
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fgMuted
            }
        }
    }

    // ==================== OUTPUT SECTION ====================
    Text {
        text: "Output"
        font.family: Theme.fontJp
        font.pixelSize: 13
        font.weight: Font.DemiBold
        color: Theme.fgMuted
    }

    // Active Output Selector Trigger (opens floating AudioDevicePopup)
    Rectangle {
        id: outputTrigger
        width: parent.width
        height: 54
        radius: 12
        color: outPickMa.containsMouse || root.openPopupMode === "output" ? Theme.hoverSurface : Theme.cardSurface
        border.width: 1
        border.color: root.openPopupMode === "output" ? Theme.focusRing : Theme.cardBorder

        Row {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 10

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: root.hasSink ? "volume-2" : "volume-x"
                size: 16
                color: root.hasSink ? Theme.accentSubtle : Theme.fgMuted
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 54
                spacing: 1

                MarqueeText {
                    width: parent.width
                    text: root.hasSink ? root._devLabel(root.sink) : "No output device"
                    font.family: Theme.fontJp
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.hasSink ? root._devBus(root.sink, false) : "Check device connection"
                    font.family: Theme.fontJp
                    font.pixelSize: 11
                    color: Theme.fgMuted
                }
            }

            LucideIcon {
                visible: root.sinkCount > 0
                anchors.verticalCenter: parent.verticalCenter
                name: "chevron-down"
                size: 15
                color: Theme.fgMuted
                rotation: root.openPopupMode === "output" ? 180 : 0
            }
        }

        MouseArea {
            id: outPickMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: root.sinkCount > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: {
                if (root.sinkCount > 0) {
                    const pt = outputTrigger.mapToItem(null, 0, outputTrigger.height + 6);
                    root.requestDevicePopup("output", pt.y);
                }
            }
        }
    }

    CapsuleSlider {
        width: parent.width
        label: "Output volume"
        iconName: (!root.hasSink || root.sinkMuted || root.sinkVol === 0) ? "volume-x" : (root.sinkVol < 0.4 ? "volume-1" : "volume-2")
        muted: root.sinkMuted
        disabled: !root.hasSink
        value: root.sinkVol
        maxValue: 1.0
        showDetailPill: true
        valueText: root.hasSink ? (Math.round(root.sinkVol * 100) + "%") : "—"
        onIconClicked: {
            if (root.hasSink) {
                root.sink.audio.muted = !root.sink.audio.muted;
                ShellState.showVolumeOsd(root.sink.audio.volume, root.sink.audio.muted);
            }
        }
        onMoved: v => {
            if (root.hasSink) {
                root.sink.audio.volume = v;
                if (root.sink.audio.muted && v > 0)
                    root.sink.audio.muted = false;
                ShellState.showVolumeOsd(v, root.sink.audio.muted);
            }
        }
    }

    Text {
        visible: root.hasSink && root.sinkMuted
        width: parent.width
        text: "Muted while preserving " + Math.round(root.sinkVol * 100) + "% level."
        font.family: Theme.fontJp
        font.pixelSize: 11
        color: Theme.fgMuted
    }

    // ==================== INPUT (MICROPHONE) SECTION ====================
    Text {
        text: "Input (Microphone)"
        font.family: Theme.fontJp
        font.pixelSize: 13
        font.weight: Font.DemiBold
        color: Theme.fgMuted
    }

    // Active Input Selector Trigger (opens floating AudioDevicePopup)
    Rectangle {
        id: inputTrigger
        width: parent.width
        height: 54
        radius: 12
        color: inPickMa.containsMouse || root.openPopupMode === "input" ? Theme.hoverSurface : Theme.cardSurface
        border.width: 1
        border.color: root.openPopupMode === "input" ? Theme.focusRing : Theme.cardBorder

        Row {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 10

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: (!root.hasSource || root.sourceMuted) ? "mic-off" : "mic"
                size: 16
                color: (root.hasSource && !root.sourceMuted) ? Theme.accentSubtle : Theme.fgMuted
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 54
                spacing: 1

                MarqueeText {
                    width: parent.width
                    text: root.hasSource ? root._devLabel(root.source) : "No input device"
                    font.family: Theme.fontJp
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.hasSource ? root._devBus(root.source, true) : "Connect a device to select"
                    font.family: Theme.fontJp
                    font.pixelSize: 11
                    color: Theme.fgMuted
                }
            }

            LucideIcon {
                visible: root.sourceCount > 0
                anchors.verticalCenter: parent.verticalCenter
                name: "chevron-down"
                size: 15
                color: Theme.fgMuted
                rotation: root.openPopupMode === "input" ? 180 : 0
            }
        }

        MouseArea {
            id: inPickMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: root.sourceCount > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: {
                if (root.sourceCount > 0) {
                    const pt = inputTrigger.mapToItem(null, 0, inputTrigger.height + 6);
                    root.requestDevicePopup("input", pt.y);
                }
            }
        }
    }

    CapsuleSlider {
        width: parent.width
        label: "Microphone volume"
        iconName: (!root.hasSource || root.sourceMuted) ? "mic-off" : "mic"
        muted: root.sourceMuted
        disabled: !root.hasSource
        value: root.sourceVol
        maxValue: 1.0
        showDetailPill: true
        valueText: root.hasSource ? (Math.round(root.sourceVol * 100) + "%") : "—"
        onIconClicked: {
            if (root.hasSource) {
                root.source.audio.muted = !root.source.audio.muted;
                ShellState.showMicOsd(root.source.audio.volume, root.source.audio.muted);
            }
        }
        onMoved: v => {
            if (root.hasSource) {
                root.source.audio.volume = v;
                if (root.source.audio.muted && v > 0)
                    root.source.audio.muted = false;
                ShellState.showMicOsd(v, root.source.audio.muted);
            }
        }
    }

    Rectangle {
        width: parent.width
        height: 40
        radius: 10
        color: Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Item {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "Input level"
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fgMuted
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: !root.hasSource
                    ? "No input device"
                    : (root.sourceMuted ? "Muted" : "Monitoring input")
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: (!root.hasSource || root.sourceMuted) ? Theme.fgMuted : Theme.accentSubtle
            }
        }
    }

    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: !root.hasSource
            ? "Volume is —. Connect a device to select."
            : (root.sourceMuted
                ? ("Muted while preserving " + Math.round(root.sourceVol * 100) + "% level.")
                : "Volume and mute apply to the selected device.")
        font.family: Theme.fontJp
        font.pixelSize: 11
        color: Theme.fgMuted
    }

    // Settings App Launcher
    Rectangle {
        width: parent.width
        height: 50
        radius: 12
        color: sndSetMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Row {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 10

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 28
                spacing: 1
                Text {
                    text: "Advanced sound settings"
                    font.family: Theme.fontJp
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: Theme.fg
                }
                Text {
                    text: "Open in Settings"
                    font.family: Theme.fontJp
                    font.pixelSize: 11
                    color: Theme.fgMuted
                }
            }

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: "external-link"
                size: 15
                color: Theme.fgMuted
            }
        }

        MouseArea {
            id: sndSetMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                ShellState.closePanels();
                Config.launchCommand(Config.appAudioControl);
            }
        }
    }
}
