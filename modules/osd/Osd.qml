import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../common"

// Floating OSD capsule (top-center, standalone 81.44% surface, blur 24px)
PanelWindow {
    id: win

    property bool shown: false

    Component.onCompleted: Qt.callLater(() => {
        win.shown = ShellState.osdVisible;
    })

    Connections {
        target: ShellState
        function onOsdVisibleChanged() {
            win.shown = ShellState.osdVisible;
        }
        function onOsdIconChanged() {
            if (win.shown)
                iconPulseAnim.restart();
        }
    }

    WlrLayershell.namespace: "kamimusubi-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    mask: Region {}

    anchors {
        top: true
    }

    margins {
        top: 8
    }

    implicitWidth: 288
    implicitHeight: 84
    exclusiveZone: 0
    color: "transparent"

    Rectangle {
        id: capsule
        width: ShellState.osdShowBar ? 276 : 252
        height: 56
        anchors.horizontalCenter: parent.horizontalCenter
        y: 12
        radius: 16
        color: Theme.standaloneSurface
        border.width: 1
        border.color: Theme.windowBorder

        Behavior on width {
            NumberAnimation {
                duration: 150
                easing.type: Easing.OutCubic
            }
        }

        opacity: win.shown ? 1.0 : 0.0
        scale: win.shown ? 1.0 : 0.94
        transformOrigin: Item.Top

        transform: Translate {
            y: win.shown ? 0 : -14
            Behavior on y {
                NumberAnimation {
                    duration: win.shown ? 210 : 185
                    easing.type: win.shown ? Easing.OutCubic : Easing.InOutCubic
                }
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: win.shown ? 170 : 160
                easing.type: Easing.OutCubic
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: win.shown ? 210 : 185
                easing.type: win.shown ? Easing.OutCubic : Easing.InOutCubic
            }
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 12

            LucideIcon {
                id: osdIconItem
                anchors.verticalCenter: parent.verticalCenter
                name: ShellState.osdIcon
                size: 18
                color: (!ShellState.osdShowBar && ShellState.osdAccent) ? Theme.accent : Theme.fg

                SequentialAnimation {
                    id: iconPulseAnim
                    NumberAnimation {
                        target: osdIconItem
                        property: "scale"
                        to: 1.2
                        duration: 90
                        easing.type: Easing.OutQuad
                    }
                    NumberAnimation {
                        target: osdIconItem
                        property: "scale"
                        to: 1.0
                        duration: 130
                        easing.type: Easing.OutCubic
                    }
                }
            }

            Rectangle {
                id: track
                visible: ShellState.osdShowBar
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 18 - 56 - 24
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
                visible: !ShellState.osdShowBar
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 18 - 92 - 24
                elide: Text.ElideRight
                text: ShellState.osdLabel
                font.family: Theme.fontUi
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.fg
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: ShellState.osdShowBar ? 56 : 92
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                text: ShellState.osdText
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: (!ShellState.osdShowBar && ShellState.osdAccent) ? Theme.accentSubtle : Theme.fg
            }
        }
    }
}
