import QtQuick
import "../../core"
import "../../services"

// Penpot 36 / Scroll position Dark — States and rules:
// Fixed 36x28 slot, 32px continuous track; empty "—", 1 window "1/1" (no marker),
// 2..99 single-line + marker, 100+ two-line + k-abbreviation, unfocused "—/N" (no marker)
BarButton {
    id: root

    required property string monitorName

    readonly property var info: ScrollerService.infoFor(monitorName)
    readonly property int current: info.current || 0
    readonly property int total: info.total || 0
    readonly property string activeTitle: info.activeTitle || ""
    readonly property bool isTwoLine: total >= 100
    readonly property bool showMarker: total >= 2 && current >= 1 && current <= total

    function fmtNum(n) {
        if (n >= 1000)
            return Math.floor(n / 1000) + "k";
        return String(n);
    }

    visible: info.visible
    width: Config.barInnerWidth
    height: visible ? 28 : 0
    radius: 8
    showActiveBar: false

    tooltipScreen: monitorName
    tooltipIcon: "app-window"
    tooltipTitle: "Scroll Position"
    tooltipBody: {
        if (total === 0)
            return "No windows";
        const pos = current > 0 ? ("Window " + current + " of " + total) : ("Unfocused · " + total + (total === 1 ? " window" : " windows"));
        return activeTitle ? (pos + "\n" + activeTitle) : pos;
    }
    tooltipFooter: total > 0 ? "Click to toggle overview" : "Empty workspace"

    onClicked: ScrollerService.toggleOverview(root.monitorName)

    Item {
        anchors.fill: parent

        // Single-line (empty, 1..99, unfocused)
        Row {
            visible: !root.isTwoLine
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 2
            spacing: 0

            Text {
                text: root.total === 0 ? "—" : (root.current > 0 ? String(root.current) : "—")
                font.family: Theme.fontUi
                font.pixelSize: 11
                font.weight: (root.total > 0 && root.current > 0) ? Font.DemiBold : Font.Medium
                color: (root.total > 0 && root.current > 0) ? Theme.fg : Theme.fgMuted
            }

            Text {
                visible: root.total > 0
                text: "/" + String(root.total)
                font.family: Theme.fontUi
                font.pixelSize: 11
                font.weight: Font.Normal
                color: Theme.fgMuted
            }
        }

        // Two-line (100+ windows)
        Column {
            visible: root.isTwoLine
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            spacing: -2

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.current > 0 ? root.fmtNum(root.current) : "—"
                font.family: Theme.fontUi
                font.pixelSize: 10
                font.weight: Font.DemiBold
                color: Theme.accentSubtle
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "/" + root.fmtNum(root.total)
                font.family: Theme.fontUi
                font.pixelSize: 9
                font.weight: Font.Medium
                color: Theme.fgMuted
            }
        }

        // Continuous 32px track + 4x3 marker (hidden on empty / 1 window / unfocused)
        Item {
            width: 32
            height: 4
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 2

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 2
                radius: 1
                color: Theme.scrollTrack
            }

            Rectangle {
                visible: root.showMarker
                readonly property real maxTravel: 26
                readonly property real ratio: root.total > 1 ? ((root.current - 1) / (root.total - 1)) : 0

                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 3
                radius: 1.5
                color: Theme.accent
                x: Math.round(maxTravel * Math.max(0, Math.min(1, ratio)))

                Behavior on x {
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }
}
