pragma ComponentBehavior: Bound
import QtQuick
import "../../core"
import "../../services"
import "../common"

// Penpot 20 / 25 Resource Monitor Summary Card
// Regular: 152px tall with 112px circular rings (CPU, RAM, GPU)
// Compact: 48px tall 3-column inline summary with detail chevron
Rectangle {
    id: root

    property bool compact: false
    property bool interactive: true

    signal clicked()

    readonly property string ramPairText: SystemMetrics.ramReady
        ? (SystemMetrics.ramUsedGb.toFixed(1) + " / " + Math.round(SystemMetrics.ramTotalGb) + " GB")
        : "…"

    height: compact ? 48 : 152
    radius: 14
    color: Theme.cardSurface
    border.width: 1
    border.color: Theme.cardBorder

    MouseArea {
        id: cardMa
        anchors.fill: parent
        enabled: root.interactive
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }

    // Regular Mode: Three 112x112 Circular Progress Rings
    Row {
        visible: !root.compact
        anchors.centerIn: parent
        spacing: SystemMetrics.hasGpu ? 12 : 36

        ResourceRing {
            iconName: "cpu"
            label: "CPU"
            valueText: SystemMetrics.cpuReady ? (SystemMetrics.cpuPercent + "%") : "—"
            subText: SystemMetrics.cpuTempC >= 0 ? (SystemMetrics.cpuTempC + "°C") : ""
            fraction: SystemMetrics.cpuReady ? (SystemMetrics.cpuPercent / 100.0) : 0
            critical: SystemMetrics.cpuPercent >= 85
        }

        ResourceRing {
            iconName: "memory-stick"
            label: "RAM"
            valueText: root.ramPairText
            fraction: SystemMetrics.ramReady ? (SystemMetrics.ramPercent / 100.0) : 0
            critical: SystemMetrics.ramPercent >= 85
        }

        ResourceRing {
            visible: SystemMetrics.hasGpu
            iconName: "gpu"
            label: "GPU"
            valueText: SystemMetrics.gpuPercent + "%"
            subText: SystemMetrics.gpuTempC >= 0 ? (SystemMetrics.gpuTempC + "°C") : ""
            fraction: SystemMetrics.gpuPercent / 100.0
            critical: SystemMetrics.gpuPercent >= 85
        }
    }

    // Compact Mode: 48px 3-column inline summary
    Item {
        visible: root.compact
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12

        Row {
            anchors.left: parent.left
            anchors.right: compactChev.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            CompactMetric {
                width: SystemMetrics.hasGpu ? 92 : 140
                iconName: "cpu"
                label: "CPU"
                valueText: SystemMetrics.cpuReady ? (SystemMetrics.cpuPercent + "%") : "—"
                critical: SystemMetrics.cpuPercent >= 85
            }

            CompactMetric {
                width: SystemMetrics.hasGpu ? 126 : 160
                iconName: "memory-stick"
                label: "RAM"
                valueText: root.ramPairText
                critical: SystemMetrics.ramPercent >= 85
            }

            CompactMetric {
                visible: SystemMetrics.hasGpu
                width: 92
                iconName: "gpu"
                label: "GPU"
                valueText: SystemMetrics.gpuPercent + "%"
                critical: SystemMetrics.gpuPercent >= 85
            }
        }

        LucideIcon {
            id: compactChev
            visible: root.interactive
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            name: "chevron-right"
            size: 14
            color: Theme.fgMuted
        }
    }

    component ResourceRing: Item {
        id: ring
        property string iconName: "cpu"
        property string label: "CPU"
        property string valueText: "0%"
        property string subText: ""
        property real fraction: 0.0
        property bool critical: false

        width: 112
        height: 112

        // Lightweight SVG ring avoids three QQuickContext2D Canvas backing buffers in Control Center.
        Image {
            id: arcImg
            anchors.fill: parent
            sourceSize: Qt.size(224, 224)
            cache: false
            smooth: true
            mipmap: false

            readonly property real frac: Math.max(0, Math.min(1, ring.fraction))
            readonly property color trackCol: Theme.track
            readonly property color fillCol: ring.critical ? Theme.danger : Theme.accent

            function _hex(c) {
                const r = Math.round(c.r * 255).toString(16).padStart(2, "0");
                const g = Math.round(c.g * 255).toString(16).padStart(2, "0");
                const b = Math.round(c.b * 255).toString(16).padStart(2, "0");
                return "#" + r + g + b;
            }

            source: {
                if (root.compact || !ring.visible)
                    return "";
                const r = 50;
                const circ = 2 * Math.PI * r;
                const track = _hex(trackCol);
                let arc = "";
                if (frac > 0.005) {
                    const fill = _hex(fillCol);
                    const dash = (circ * frac).toFixed(2);
                    arc = '<circle cx="56" cy="56" r="' + r + '" fill="none" stroke="' + fill
                        + '" stroke-width="6" stroke-linecap="round" stroke-dasharray="' + dash + ' '
                        + circ.toFixed(2) + '" transform="rotate(-90 56 56)"/>';
                }
                const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="112" height="112" viewBox="0 0 112 112">'
                    + '<circle cx="56" cy="56" r="' + r + '" fill="none" stroke="' + track + '" stroke-width="6"/>'
                    + arc + '</svg>';
                return "data:image/svg+xml;utf8," + encodeURIComponent(svg);
            }
        }

        Column {
            anchors.centerIn: parent
            spacing: 2
            width: parent.width - 20

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 4

                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: ring.iconName
                    size: 14
                    color: Theme.fgMuted
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: ring.label
                    font.family: Theme.fontUi
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: ring.valueText
                font.family: Theme.fontUi
                font.pixelSize: 11
                font.weight: Font.Medium
                color: ring.critical ? Theme.criticalFg : Theme.fgMuted
            }

            Text {
                visible: ring.subText.length > 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: ring.subText
                font.family: Theme.fontUi
                font.pixelSize: 10
                color: Theme.fgMuted
            }
        }
    }

    component CompactMetric: Column {
        id: cm
        property string iconName: "cpu"
        property string label: "CPU"
        property string valueText: "0%"
        property bool critical: false

        spacing: 2

        Row {
            spacing: 5
            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: cm.iconName
                size: 13
                color: Theme.fgMuted
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: cm.label
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Theme.fg
            }
        }

        Text {
            width: parent.width
            elide: Text.ElideRight
            text: cm.valueText
            font.family: Theme.fontUi
            font.pixelSize: 11
            color: cm.critical ? Theme.criticalFg : Theme.fgMuted
        }
    }
}
