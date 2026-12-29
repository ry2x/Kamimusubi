pragma ComponentBehavior: Bound
import QtQuick
import "../../core"
import "../../services"
import "../common"

// Penpot 39 / システム更新 & Penpot 40 / 更新：確認失敗
Column {
    id: root

    signal back()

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
                text: "System Updates"
                font.family: Theme.fontJp
                font.pixelSize: 19
                font.weight: Font.DemiBold
                color: Theme.fg
            }
            Text {
                text: "Opening this page does not apply updates"
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fgMuted
            }
        }
    }

    // Status Notice Banner
    Rectangle {
        width: parent.width
        height: noticeText.implicitHeight + 22
        radius: 12
        color: UpdatesService.checkFailed ? "#442e35" : Theme.cardSurface
        border.width: 1
        border.color: UpdatesService.checkFailed ? Theme.withAlpha(Theme.criticalFg, 0.55) : Theme.cardBorder

        Text {
            id: noticeText
            anchors.fill: parent
            anchors.margins: 12
            wrapMode: Text.WordWrap
            text: {
                if (UpdatesService.checking)
                    return "Checking for package updates…";
                if (UpdatesService.checkFailed)
                    return "Could not check for updates. Check your network and package database, then try again.";
                if (UpdatesService.count > 0)
                    return UpdatesService.count + (UpdatesService.count === 1 ? " update available." : " updates available.") + " Review packages before applying.";
                return "Your system is up to date.";
            }
            font.family: Theme.fontJp
            font.pixelSize: 12
            color: UpdatesService.checkFailed ? Theme.criticalFg : Theme.fg
        }
    }

    // Package Summary Card
    Rectangle {
        visible: UpdatesService.count > 0
        width: parent.width
        height: pkgCol.implicitHeight + 24
        radius: 14
        color: Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Column {
            id: pkgCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 6

            Row {
                spacing: 8
                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "package"
                    size: 16
                    color: Theme.accentSubtle
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "System packages (" + UpdatesService.count + ")"
                    font.family: Theme.fontJp
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }
            }

            Repeater {
                model: UpdatesService.packages.slice(0, 8)
                delegate: Text {
                    required property string modelData
                    width: pkgCol.width
                    elide: Text.ElideRight
                    text: modelData
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                    color: Theme.fgMuted
                }
            }

            Text {
                visible: UpdatesService.packages.length > 8
                text: "+" + (UpdatesService.packages.length - 8) + " more…"
                font.family: Theme.fontJp
                font.pixelSize: 11
                color: Theme.accentSubtle
            }
        }
    }

    // Actions Row (Penpot 39: 更新を再確認 / 更新ツールを開く)
    Row {
        width: parent.width
        spacing: 8

        Rectangle {
            width: (parent.width - 8) / 2
            height: 38
            radius: 10
            color: (!UpdatesService.checking && recheckMa.containsMouse) ? Theme.hoverSurface : Theme.cardSurface
            border.width: 1
            border.color: Theme.cardBorder
            opacity: UpdatesService.checking ? 0.8 : 1.0

            Row {
                anchors.centerIn: parent
                spacing: 6
                LucideIcon {
                    id: recheckIcon
                    anchors.verticalCenter: parent.verticalCenter
                    name: "refresh-cw"
                    size: 14
                    color: Theme.fg

                    NumberAnimation on rotation {
                        from: 0
                        to: 360
                        duration: 900
                        loops: Animation.Infinite
                        running: UpdatesService.checking
                        onRunningChanged: if (!running) recheckIcon.rotation = 0
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: UpdatesService.checking
                        ? "Checking…"
                        : (UpdatesService.checkFailed ? "Retry check" : "Check again")
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fg
                }
            }

            MouseArea {
                id: recheckMa
                anchors.fill: parent
                enabled: !UpdatesService.checking
                hoverEnabled: true
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: UpdatesService.refresh()
            }
        }

        Rectangle {
            width: (parent.width - 8) / 2
            height: 38
            radius: 10
            color: launchMa.containsMouse ? Theme.withAlpha(Theme.accent, 0.88) : Theme.accent

            Row {
                anchors.centerIn: parent
                spacing: 6
                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "external-link"
                    size: 14
                    color: Theme.fgOnAccent
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Open updater"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Theme.fgOnAccent
                }
            }

            MouseArea {
                id: launchMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    ShellState.closePanels();
                    UpdatesService.launchUpdate();
                }
            }
        }
    }

    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: "Download, installation, and reboot are reviewed and run in the updater."
            + (UpdatesService.lastCheckedText ? ("\nLast checked " + UpdatesService.lastCheckedText) : "")
        font.family: Theme.fontJp
        font.pixelSize: 12
        color: Theme.fgMuted
    }
}
