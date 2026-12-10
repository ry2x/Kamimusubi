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

        Canvas {
            id: arcCanvas
            anchors.fill: parent
            antialiasing: true

            property real frac: Math.max(0, Math.min(1, ring.fraction))
            property color trackCol: Theme.track
            property color fillCol: ring.critical ? Theme.danger : Theme.accent

            onFracChanged: requestPaint()
            onTrackColChanged: requestPaint()
            onFillColChanged: requestPaint()
            Component.onCompleted: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const cx = width / 2;
                const cy = height / 2;
                const radius = Math.min(cx, cy) - 6;
                const lineW = 6;
                const start = -Math.PI / 2;

                ctx.lineWidth = lineW;
                ctx.lineCap = "round";

                // Background ring track
                ctx.beginPath();
                ctx.strokeStyle = trackCol;
                ctx.arc(cx, cy, radius, 0, Math.PI * 2);
                ctx.stroke();

                // Active progress arc
                if (frac > 0.005) {
                    ctx.beginPath();
                    ctx.strokeStyle = fillCol;
                    ctx.arc(cx, cy, radius, start, start + Math.PI * 2 * frac);
                    ctx.stroke();
                }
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
