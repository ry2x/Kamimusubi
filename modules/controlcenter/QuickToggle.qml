import QtQuick
import "../../core"
import "../common"

// Penpot 04 / 20 / 27 Control Center Quick Control Tile (188x56, r=14, 32px circular state surface)
Rectangle {
    id: root

    property string title: ""
    property string subtitle: ""
    property string iconName: "circle"
    property bool active: false
    property bool secondaryActive: false // e.g. Caffeine "Remote" mode
    property bool hasSubpage: false

    signal toggled()
    signal openSubpage()

    width: 188
    height: 56
    radius: 14
    color: (mainMa.pressed || chevMa.pressed)
        ? Theme.pressedSurface
        : ((mainMa.containsMouse || chevMa.containsMouse) ? Theme.hoverSurface : Theme.cardSurface)
    border.width: 1
    border.color: root.active ? Theme.withAlpha(Theme.accent, 0.52) : Theme.cardBorder

    Behavior on color {
        ColorAnimation { duration: 120 }
    }

    MouseArea {
        id: mainMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }

    // State icon surface (32x32 circle)
    Rectangle {
        id: iconCircle
        width: 32
        height: 32
        radius: 16
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        color: root.active
            ? Theme.accent
            : (root.secondaryActive ? Theme.activeSurface : Theme.bgHover)

        Behavior on color {
            ColorAnimation { duration: 140 }
        }

        LucideIcon {
            anchors.centerIn: parent
            name: root.iconName
            size: 16
            color: root.active
                ? Theme.fgOnAccent
                : (root.secondaryActive ? Theme.accentSubtle : Theme.fg)
        }
    }

    // Title & confirmed state
    Column {
        anchors.left: iconCircle.right
        anchors.leftMargin: 10
        anchors.right: root.hasSubpage ? chevronBtn.left : parent.right
        anchors.rightMargin: root.hasSubpage ? 2 : 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Text {
            width: parent.width
            text: root.title
            elide: Text.ElideRight
            font.family: Theme.fontUi
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: Theme.fg
        }

        Text {
            width: parent.width
            text: root.subtitle
            elide: Text.ElideRight
            font.family: Theme.fontUi
            font.pixelSize: 12
            font.weight: Font.Normal
            color: (root.active || root.secondaryActive) ? Theme.accentSubtle : Theme.fgMuted
        }
    }

    // Detail chevron button
    Rectangle {
        id: chevronBtn
        visible: root.hasSubpage
        width: 28
        height: 40
        radius: 8
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        color: chevMa.pressed
            ? Theme.pressedSurface
            : (chevMa.containsMouse ? Theme.hoverSurface : "transparent")

        LucideIcon {
            anchors.centerIn: parent
            name: "chevron-right"
            size: 14
            color: Theme.fgMuted
        }

        MouseArea {
            id: chevMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openSubpage()
        }
    }
}
