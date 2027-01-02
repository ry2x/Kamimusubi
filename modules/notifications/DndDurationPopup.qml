pragma ComponentBehavior: Bound
import QtQuick
import "../../core"
import "../../services"
import "../common"

// Penpot 07 / PROTO / dark / DND duration (300x260, r=16 floating popup)
Rectangle {
    id: root

    signal dismissed

    width: 300
    height: contentCol.implicitHeight + 24
    radius: 16
    color: Theme.bgCard
    border.width: 1
    border.color: Theme.cardBorder
    clip: true

    MouseArea {
        anchors.fill: parent
        z: -1
    }

    Column {
        id: contentCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        spacing: 6

        Text {
            leftPadding: 4
            bottomPadding: 4
            text: "Pause notifications"
            font.family: Theme.fontUi
            font.pixelSize: 15
            font.weight: Font.DemiBold
            color: Theme.fg
        }

        Repeater {
            model: [
                {
                    id: "manual",
                    label: "Until turned off"
                },
                {
                    id: "1h",
                    label: "For 1 hour"
                },
                {
                    id: "tomorrow",
                    label: "Until tomorrow, 07:00"
                }
            ]

            delegate: Rectangle {
                id: durationOption
                required property var modelData
                readonly property bool selected: ShellState.dndEnabled && NotificationService.dndMode === modelData.id

                width: contentCol.width
                height: 44
                radius: 10
                color: selected ? Theme.activeSurface : (optMa.pressed ? Theme.pressedSurface : (optMa.containsMouse ? Theme.hoverSurface : "transparent"))

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 24
                        text: durationOption.modelData.label
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        font.weight: durationOption.selected ? Font.DemiBold : Font.Medium
                        color: durationOption.selected ? Theme.accentSubtle : Theme.fg
                    }

                    LucideIcon {
                        visible: durationOption.selected
                        anchors.verticalCenter: parent.verticalCenter
                        name: "check"
                        size: 15
                        color: Theme.accentSubtle
                    }
                }

                MouseArea {
                    id: optMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        NotificationService.setDndDuration(durationOption.modelData.id);
                        root.dismissed();
                    }
                }
            }
        }

        // Turn off option when currently active
        Rectangle {
            visible: ShellState.dndEnabled
            width: contentCol.width
            height: 40
            radius: 10
            color: offMa.containsMouse ? Theme.hoverSurface : Theme.bgElevated

            Text {
                anchors.centerIn: parent
                text: "Resume notifications"
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Theme.fg
            }

            MouseArea {
                id: offMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    NotificationService.setDndDuration("off");
                    root.dismissed();
                }
            }
        }

        Text {
            width: contentCol.width
            leftPadding: 4
            topPadding: 4
            wrapMode: Text.WordWrap
            text: "History continues while banners are paused."
            font.family: Theme.fontUi
            font.pixelSize: 12
            color: Theme.fgMuted
        }
    }
}
