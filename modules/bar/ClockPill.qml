import QtQuick
import Quickshell
import "../../core"

// Penpot 34 / Clock & Date Notification Center Entry:
// Regular: 34x104 (HH 18 / MM 18 / MM/dd 10 / DDD 9)
// Compact: 34x54  (HH 18 / MM 18)
// Minimal: 34x44  (HH 16 / MM 16)
BarButton {
    id: root

    required property string monitorName
    property string densityMode: "regular" // "regular" | "compact" | "minimal"

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    readonly property string hourStr: Qt.formatDateTime(clock.date, "HH")
    readonly property string minStr: Qt.formatDateTime(clock.date, "mm")
    readonly property string dateStr: Qt.formatDateTime(clock.date, "MM/dd")
    readonly property string weekdayStr: Qt.formatDateTime(clock.date, "ddd").toUpperCase()
    readonly property string fullDateEn: Qt.formatDateTime(clock.date, "dddd, MMMM d, yyyy")

    width: Config.barInnerWidth
    height: densityMode === "regular" ? 108 : (densityMode === "compact" ? 54 : 44)
    radius: 10
    // Penpot NC / dark / all: Notifications bell owns the active state when visible;
    // ClockPill only shows active in Minimal mode where the bell button is hidden.
    active: densityMode === "minimal" && ShellState.isPanelOpen("notifications")
    showActiveBar: true

    // Keep Penpot card pill color at rest (#2b3340)
    color: {
        if (pressedInside)
            return Theme.pressedSurface;
        if (active)
            return Theme.activeSurface;
        if (hovered)
            return Theme.hoverSurface;
        return Theme.pillSurface;
    }

    tooltipScreen: monitorName
    tooltipIcon: "clock"
    tooltipTitle: hourStr + ":" + minStr
    tooltipBody: fullDateEn
    tooltipFooter: active ? "Click to close Notification Center" : "Click to open Notification Center"

    onClicked: ShellState.togglePanel("notifications", root.monitorName)

    Column {
        anchors.centerIn: parent
        spacing: root.densityMode === "regular" ? 1 : -1

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.hourStr
            font.family: Theme.fontUi
            font.pixelSize: root.densityMode === "minimal" ? 16 : 18
            font.weight: Font.DemiBold
            color: Theme.fg
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.minStr
            font.family: Theme.fontUi
            font.pixelSize: root.densityMode === "minimal" ? 16 : 18
            font.weight: Font.DemiBold
            color: Theme.fg
        }

        Item {
            visible: root.densityMode === "regular"
            width: 1
            height: 4
        }

        Text {
            visible: root.densityMode === "regular"
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.dateStr
            font.family: Theme.fontUi
            font.pixelSize: 11
            font.weight: Font.Medium
            color: Theme.fgMuted
        }

        Text {
            visible: root.densityMode === "regular"
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.weekdayStr
            font.family: Theme.fontUi
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.letterSpacing: 0.4
            color: Theme.fg
        }
    }
}
