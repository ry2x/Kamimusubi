pragma ComponentBehavior: Bound
import QtQuick
import "../../core"
import "../common"

// Penpot 38 / Caffeine Mode Selector Subpage (mirrors PowerProfilePage)
Column {
    id: root

    signal back()

    readonly property var modes: [
        {
            id: "active",
            icon: "coffee",
            title: "Active",
            desc: "Keep display awake · no auto-sleep"
        },
        {
            id: "remote",
            icon: "server",
            title: "Remote",
            desc: "Allow display off · no auto-sleep"
        },
        {
            id: "inactive",
            icon: "moon",
            title: "Inactive",
            desc: "Default display & sleep behavior"
        }
    ]

    spacing: 10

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
                text: "Caffeine"
                font.family: Theme.fontJp
                font.pixelSize: 19
                font.weight: Font.DemiBold
                color: Theme.fg
            }
            Text {
                text: "Control idle display and sleep behavior"
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fgMuted
            }
        }
    }

    Repeater {
        model: root.modes

        delegate: Rectangle {
            id: modeItem
            required property var modelData
            readonly property bool selected: ShellState.caffeineMode === modelData.id

            width: root.width
            height: 58
            radius: 12
            color: selected ? Theme.activeSurface : (cMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface)
            border.width: 1
            border.color: selected ? Theme.focusRing : Theme.cardBorder

            Row {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 12

                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: modeItem.modelData.icon
                    size: 16
                    color: modeItem.selected ? Theme.accentSubtle : Theme.fgMuted
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 56
                    spacing: 2

                    Text {
                        text: modeItem.modelData.title
                        font.family: Theme.fontJp
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: modeItem.modelData.desc
                        font.family: Theme.fontJp
                        font.pixelSize: 12
                        color: modeItem.selected ? Theme.accentSubtle : Theme.fgMuted
                    }
                }

                LucideIcon {
                    visible: modeItem.selected
                    anchors.verticalCenter: parent.verticalCenter
                    name: "check"
                    size: 16
                    color: Theme.accentSubtle
                }
            }

            MouseArea {
                id: cMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    ShellState.setCaffeineMode(modeItem.modelData.id);
                    ShellState.showCaffeineOsd();
                }
            }
        }
    }

    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: "Remote lets the display dim, lock, and turn off while preventing system suspend. Mode resets automatically on reboot."
        font.family: Theme.fontJp
        font.pixelSize: 12
        color: Theme.fgMuted
    }
}
