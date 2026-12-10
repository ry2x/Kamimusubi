import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../common"

// Floating OSD capsule (bottom-center, standalone 81.44% surface, blur 24px)
PanelWindow {
    id: win

    WlrLayershell.namespace: "kamimusubi-osd"
    WlrLayershell.layer: WlrLayer.Overlay

    anchors {
        bottom: true
    }

    margins {
        bottom: 36
    }

    implicitWidth: 268
    implicitHeight: 56
    exclusiveZone: 0
    color: "transparent"

    Rectangle {
        anchors.fill: parent
        radius: 16
        color: Theme.standaloneSurface
        border.width: Theme.windowBorderWidth
        border.color: Theme.windowBorder

        Row {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 12

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: ShellState.osdIcon
                size: 18
                color: Theme.fg
            }

            Rectangle {
                id: track
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 18 - 44 - 24
                height: 8
                radius: 4
                color: Theme.track

                Rectangle {
                    width: Math.round(track.width * ShellState.osdValue)
                    height: parent.height
                    radius: 4
                    color: Theme.accent

                    Behavior on width {
                        NumberAnimation {
                            duration: 90
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 44
                horizontalAlignment: Text.AlignRight
                text: ShellState.osdText
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: Theme.fg
            }
        }
    }
}
