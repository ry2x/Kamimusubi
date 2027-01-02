pragma ComponentBehavior: Bound
import QtQuick
import "../../core"
import "../../services"
import "../common"

// Penpot 07 / PROTO / dark / regular / settings (420px subview)
Column {
    id: root

    signal back
    signal closePanel

    spacing: 10

    // Header
    Item {
        width: parent.width
        height: 44

        IconButton {
            id: backBtn
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            iconName: "chevron-left"
            iconSize: 18
            baseColor: "transparent"
            onClicked: root.back()
        }

        Text {
            anchors.left: backBtn.right
            anchors.leftMargin: 8
            anchors.right: closeBtn.left
            anchors.verticalCenter: parent.verticalCenter
            text: "Notification settings"
            font.family: Theme.fontUi
            font.pixelSize: 19
            font.weight: Font.DemiBold
            color: Theme.fg
        }

        IconButton {
            id: closeBtn
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            iconName: "x"
            iconSize: 18
            baseColor: Theme.pillSurface
            onClicked: root.closePanel()
        }
    }

    ConfigSaveError {}

    // 4 Penpot preference cards
    PrefSwitchCard {
        width: parent.width
        title: "Show banners"
        desc: "Display notifications on the desktop"
        checked: NotificationService.prefShowBanners
        onToggled: NotificationService.setPrefShowBanners(!NotificationService.prefShowBanners)
    }

    PrefSwitchCard {
        width: parent.width
        title: "Play sounds"
        desc: "Play sender-provided sounds even when banners are off"
        checked: NotificationService.prefPlaySounds
        onToggled: NotificationService.setPrefPlaySounds(!NotificationService.prefPlaySounds)
    }

    PrefSwitchCard {
        width: parent.width
        title: "Allow critical alerts in DND"
        desc: "Allow enabled banners and sounds for critical alerts from unmuted apps"
        checked: NotificationService.prefAllowCriticalInDnd
        onToggled: NotificationService.setPrefAllowCriticalInDnd(!NotificationService.prefAllowCriticalInDnd)
    }

    // Read-only privacy note (Penpot 11 / Wayland ext-session-lock-v1: lock screen shows count only)
    Rectangle {
        width: parent.width
        height: 54
        radius: 12
        color: Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Row {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 10

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: "lock"
                size: 16
                color: Theme.accentSubtle
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 26
                spacing: 1

                Text {
                    text: "Lock screen privacy"
                    font.family: Theme.fontJp
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: Theme.fg
                }

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: "Sender, title, body, images, and actions stay hidden while locked"
                    font.family: Theme.fontJp
                    font.pixelSize: 11
                    color: Theme.fgMuted
                }
            }
        }
    }

    Text {
        topPadding: 6
        text: "APPLICATIONS"
        font.family: Theme.fontUi
        font.pixelSize: 12
        font.weight: Font.DemiBold
        color: Theme.fgMuted
    }

    Rectangle {
        visible: NotificationService.knownApps.length === 0
        width: parent.width
        height: 56
        radius: 14
        color: Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Text {
            anchors.centerIn: parent
            text: "Applications appear here after sending alerts"
            font.family: Theme.fontUi
            font.pixelSize: 12
            color: Theme.fgMuted
        }
    }

    Repeater {
        model: NotificationService.knownApps

        delegate: Rectangle {
            id: appItem
            required property string modelData
            readonly property bool muted: NotificationService.isAppMuted(modelData)

            width: root.width
            height: 60
            radius: 14
            color: Theme.cardSurface
            border.width: 1
            border.color: Theme.cardBorder

            Row {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 12

                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: appItem.muted ? "bell-off" : "bell"
                    size: 16
                    color: appItem.muted ? Theme.fgMuted : Theme.accentSubtle
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 84
                    spacing: 2

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: appItem.modelData
                        font.family: Theme.fontUi
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    Text {
                        text: appItem.muted ? "Banners and sounds muted" : NotificationService.alertStatusText
                        font.family: Theme.fontUi
                        font.pixelSize: 11
                        color: Theme.fgMuted
                    }
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 42
                    height: 24
                    radius: 12
                    color: !appItem.muted ? Theme.accent : Theme.track

                    Rectangle {
                        x: !appItem.muted ? 20 : 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 20
                        height: 20
                        radius: 10
                        color: "#ffffff"
                        Behavior on x {
                            NumberAnimation {
                                duration: 120
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: NotificationService.toggleAppMuted(appItem.modelData)
                    }
                }
            }
        }
    }

    Text {
        width: parent.width
        topPadding: 6
        wrapMode: Text.WordWrap
        text: "Notification content stays hidden on the lock screen unless you choose to show it."
        font.family: Theme.fontUi
        font.pixelSize: 12
        color: Theme.fgMuted
    }

    component PrefSwitchCard: Rectangle {
        id: swCard
        property string title: ""
        property string desc: ""
        property bool checked: false
        signal toggled

        height: Math.max(76, swCol.implicitHeight + 26)
        radius: 14
        color: Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Column {
            id: swCol
            anchors.left: parent.left
            anchors.right: swPill.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 14
            anchors.rightMargin: 12
            spacing: 3

            Text {
                width: parent.width
                text: swCard.title
                font.family: Theme.fontUi
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.fg
            }

            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                text: swCard.desc
                font.family: Theme.fontUi
                font.pixelSize: 12
                color: Theme.fgMuted
            }
        }

        Rectangle {
            id: swPill
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            height: 24
            radius: 12
            color: swCard.checked ? Theme.accent : Theme.track

            Rectangle {
                x: swCard.checked ? 22 : 2
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 20
                radius: 10
                color: "#ffffff"
                Behavior on x {
                    NumberAnimation {
                        duration: 120
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: swCard.toggled()
        }
    }
}
