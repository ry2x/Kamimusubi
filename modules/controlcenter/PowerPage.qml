import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../../core"
import "../common"

// Penpot 39 / 電源 & 確認画面 (Power Subpage with Dedicated Confirmation)
Column {
    id: root

    signal back()

    property string pendingAction: ""
    property string pendingLabel: ""
    property bool pendingDanger: false

    function runConfirmed(action) {
        pendingAction = "";
        ShellState.closePanels();
        if (action === "logout")
            Hyprland.dispatch("hl.dsp.exit()");
        else if (action === "reboot")
            Quickshell.execDetached(["systemctl", "reboot"]);
        else if (action === "shutdown")
            Quickshell.execDetached(["systemctl", "poweroff"]);
    }

    spacing: 10

    // Header
    Row {
        width: parent.width
        spacing: 10

        IconButton {
            iconName: "chevron-left"
            onClicked: {
                if (root.pendingAction.length > 0)
                    root.pendingAction = "";
                else
                    root.back();
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            Text {
                text: root.pendingAction.length > 0 ? root.pendingLabel : "Power"
                font.family: Theme.fontJp
                font.pixelSize: 19
                font.weight: Font.DemiBold
                color: Theme.fg
            }
            Text {
                text: root.pendingAction.length > 0 ? "This will end your current session" : "Choose a power action"
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fgMuted
            }
        }
    }

    // Dedicated Confirmation View (Penpot 39 & Penpot 10 confirmSurface 82%)
    Rectangle {
        visible: root.pendingAction.length > 0
        width: parent.width
        height: confirmCol.implicitHeight + 36
        radius: 16
        color: Theme.confirmSurface
        border.width: 1
        border.color: root.pendingDanger ? Theme.withAlpha(Theme.danger, 0.55) : Theme.windowBorder

        Column {
            id: confirmCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 18
            spacing: 14

            Text {
                width: parent.width
                text: root.pendingLabel + "?"
                font.family: Theme.fontJp
                font.pixelSize: 19
                font.weight: Font.Bold
                color: Theme.fg
            }

            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                text: "All open applications and your session will be closed.\nSave any unsaved work before continuing."
                font.family: Theme.fontJp
                font.pixelSize: 13
                color: Theme.fgMuted
            }

            Row {
                spacing: 10
                width: parent.width

                Rectangle {
                    width: (parent.width - 10) / 2
                    height: 40
                    radius: 10
                    color: cancelMa.containsMouse ? Theme.hoverSurface : Theme.bgElevated
                    border.width: 1
                    border.color: Theme.cardBorder

                    Text {
                        anchors.centerIn: parent
                        text: "Cancel"
                        font.family: Theme.fontJp
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.fg
                    }
                    MouseArea {
                        id: cancelMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.pendingAction = ""
                    }
                }

                Rectangle {
                    width: (parent.width - 10) / 2
                    height: 40
                    radius: 10
                    color: root.pendingDanger
                        ? (confirmMa.containsMouse ? Theme.withAlpha(Theme.danger, 0.88) : Theme.danger)
                        : (confirmMa.containsMouse ? Theme.withAlpha(Theme.accent, 0.88) : Theme.accent)

                    Text {
                        anchors.centerIn: parent
                        text: root.pendingLabel
                        font.family: Theme.fontJp
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: root.pendingDanger ? Theme.fgOnDanger : Theme.fgOnAccent
                    }
                    MouseArea {
                        id: confirmMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runConfirmed(root.pendingAction)
                    }
                }
            }
        }
    }

    // Power Action Tiles (Penpot 39 order: Lock, Logout, Sleep, Restart, Shutdown)
    Column {
        visible: root.pendingAction.length === 0
        width: parent.width
        spacing: 8

        Repeater {
            model: [
                { id: "lock", label: "Lock", desc: "Lock current session", icon: "lock", confirm: false, danger: false },
                { id: "logout", label: "Log out", desc: "End session after confirmation", icon: "log-out", confirm: true, danger: false },
                { id: "suspend", label: "Suspend", desc: "Keep state and enter sleep", icon: "moon", confirm: false, danger: false },
                { id: "reboot", label: "Restart", desc: "Restart system after confirmation", icon: "rotate-ccw", confirm: true, danger: false },
                { id: "shutdown", label: "Shut down", desc: "Power off after confirmation", icon: "power", confirm: true, danger: true }
            ]

            delegate: Rectangle {
                required property var modelData
                width: root.width
                height: 56
                radius: 12
                color: pMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
                border.width: 1
                border.color: Theme.cardBorder

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12

                    Rectangle {
                        width: 34
                        height: 34
                        radius: 10
                        anchors.verticalCenter: parent.verticalCenter
                        color: modelData.danger ? Theme.withAlpha(Theme.danger, 0.24) : Theme.bgElevated

                        LucideIcon {
                            anchors.centerIn: parent
                            name: modelData.icon
                            size: 16
                            color: modelData.danger ? Theme.criticalFg : Theme.fg
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 74
                        spacing: 1
                        Text {
                            text: modelData.label
                            font.family: Theme.fontJp
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: modelData.danger ? Theme.criticalFg : Theme.fg
                        }
                        Text {
                            text: modelData.desc
                            font.family: Theme.fontJp
                            font.pixelSize: 12
                            color: Theme.fgMuted
                        }
                    }

                    LucideIcon {
                        visible: modelData.confirm
                        anchors.verticalCenter: parent.verticalCenter
                        name: "chevron-right"
                        size: 15
                        color: Theme.fgMuted
                    }
                }

                MouseArea {
                    id: pMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (modelData.confirm) {
                            root.pendingAction = modelData.id;
                            root.pendingLabel = modelData.label;
                            root.pendingDanger = modelData.danger;
                        } else if (modelData.id === "lock") {
                            ShellState.closePanels();
                            Quickshell.execDetached(["hyprlock"]);
                        } else if (modelData.id === "suspend") {
                            ShellState.closePanels();
                            Quickshell.execDetached(["systemctl", "suspend"]);
                        }
                    }
                }
            }
        }

        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            text: "Unavailable actions are shown disabled with their reason."
            font.family: Theme.fontJp
            font.pixelSize: 11
            color: Theme.fgMuted
        }
    }
}
