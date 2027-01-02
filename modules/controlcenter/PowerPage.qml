pragma ComponentBehavior: Bound

import QtQuick
import "../../services"
import "../../core"
import "../common"

// Penpot 39 / 電源 & 確認画面 (Power Subpage with Dedicated Confirmation)
Column {
    id: root

    signal back

    readonly property var actions: [
        {
            id: "lock",
            label: "Lock",
            desc: "Lock current session",
            icon: "lock",
            confirm: false,
            danger: false
        },
        {
            id: "logout",
            label: "Log out",
            desc: "End session after confirmation",
            icon: "log-out",
            confirm: true,
            danger: false
        },
        {
            id: "suspend",
            label: "Suspend",
            desc: "Keep state and enter sleep",
            icon: "moon",
            confirm: false,
            danger: false
        },
        {
            id: "reboot",
            label: "Restart",
            desc: "Restart system after confirmation",
            icon: "rotate-ccw",
            confirm: true,
            danger: false
        },
        {
            id: "shutdown",
            label: "Shut down",
            desc: "Power off after confirmation",
            icon: "power",
            confirm: true,
            danger: true
        }
    ]

    property var pending: null
    readonly property string pendingLabel: pending ? pending.label : ""
    readonly property bool pendingDanger: !!pending && pending.danger

    Component.onCompleted: {
        if (visible)
            PowerService.refresh();
    }
    onVisibleChanged: {
        pending = null;
        if (visible)
            PowerService.refresh();
    }

    function choose(action) {
        if (!PowerService.canRun(action.id))
            return;
        if (action.confirm)
            pending = action;
        else
            PowerService.run(action);
    }

    function confirmPending() {
        if (pending && PowerService.canRun(pending.id)) {
            const action = pending;
            pending = null;
            PowerService.run(action);
        }
    }

    spacing: 10

    // Header
    Row {
        width: parent.width
        spacing: 10

        IconButton {
            iconName: "chevron-left"
            onClicked: {
                if (root.pending)
                    root.pending = null;
                else
                    root.back();
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            Text {
                text: root.pending ? root.pendingLabel : "Power"
                font.family: Theme.fontJp
                font.pixelSize: 19
                font.weight: Font.DemiBold
                color: Theme.fg
            }
            Text {
                text: root.pending ? "This will end your current session" : "Choose a power action"
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fgMuted
            }
        }
    }

    // Dedicated Confirmation View (Penpot 39 & Penpot 10 confirmSurface 82%)
    Rectangle {
        visible: !!root.pending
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
                        onClicked: root.pending = null
                    }
                }

                Rectangle {
                    width: (parent.width - 10) / 2
                    height: 40
                    radius: 10
                    color: root.pendingDanger ? (confirmMa.containsMouse ? Theme.withAlpha(Theme.danger, 0.88) : Theme.danger) : (confirmMa.containsMouse ? Theme.withAlpha(Theme.accent, 0.88) : Theme.accent)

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
                        enabled: !!root.pending && PowerService.canRun(root.pending.id)
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.confirmPending()
                    }
                }
            }
        }
    }

    // Power Action Tiles (Penpot 39 order: Lock, Logout, Sleep, Restart, Shutdown)
    Column {
        visible: !root.pending
        width: parent.width
        spacing: 8

        Repeater {
            model: root.actions

            delegate: Rectangle {
                id: tile
                required property var modelData
                enabled: PowerService.canRun(modelData.id)
                opacity: enabled ? 1 : 0.62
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
                        color: tile.modelData.danger ? Theme.withAlpha(Theme.danger, 0.24) : Theme.bgElevated

                        LucideIcon {
                            anchors.centerIn: parent
                            name: tile.modelData.icon
                            size: 16
                            color: tile.modelData.danger ? Theme.criticalFg : Theme.fg
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 74
                        spacing: 1
                        Text {
                            text: tile.modelData.label
                            font.family: Theme.fontJp
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: tile.modelData.danger ? Theme.criticalFg : Theme.fg
                        }
                        Text {
                            width: parent.width
                            text: PowerService.description(tile.modelData.id, tile.modelData.desc)
                            elide: Text.ElideRight
                            font.family: Theme.fontJp
                            font.pixelSize: 12
                            color: Theme.fgMuted
                        }
                    }

                    LucideIcon {
                        visible: tile.modelData.confirm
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
                    onClicked: root.choose(tile.modelData)
                }
            }
        }

        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            visible: PowerService.busy
            text: "Power request in progress…"
            font.family: Theme.fontJp
            font.pixelSize: 11
            color: Theme.fgMuted
        }
    }
}
