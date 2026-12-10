import QtQuick
import "../../core"
import "../../services"
import "../common"

// Penpot 44 / 電池 (Battery Details Subpage)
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
                text: "Battery"
                font.family: Theme.fontJp
                font.pixelSize: 19
                font.weight: Font.DemiBold
                color: Theme.fg
            }
            Text {
                text: "Internal battery"
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fgMuted
            }
        }
    }

    // Hero Battery Card
    Rectangle {
        width: parent.width
        height: 84
        radius: 14
        color: Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Row {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 14

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: BatteryService.iconName
                size: 28
                color: BatteryService.isLow ? Theme.criticalFg : Theme.accentSubtle
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                    text: BatteryService.percentText
                    font.family: Theme.fontUi
                    font.pixelSize: 26
                    font.weight: Font.Bold
                    color: BatteryService.isLow ? Theme.criticalFg : Theme.fg
                }

                Text {
                    text: BatteryService.stateLabel + " · AC" + BatteryService.acLabel
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }
            }
        }
    }

    // Detail Rows
    Rectangle {
        width: parent.width
        height: infoCol.implicitHeight + 24
        radius: 14
        color: Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Column {
            id: infoCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 10

            // Remaining time only shown when reported by UPower (Penpot 44 rule)
            Item {
                visible: BatteryService.remainingTimeText.length > 0
                width: parent.width
                height: 22
                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: BatteryService.isCharging ? "Time to full" : "Estimated remaining"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }
                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: BatteryService.remainingTimeText
                    font.family: Theme.fontJp
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }
            }

            Item {
                width: parent.width
                height: 22
                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Charging state"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }
                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: BatteryService.stateLabel
                    font.family: Theme.fontJp
                    font.pixelSize: 13
                    color: Theme.fg
                }
            }

            Item {
                width: parent.width
                height: 22
                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "External power"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }
                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: BatteryService.acLabel
                    font.family: Theme.fontJp
                    font.pixelSize: 13
                    color: Theme.fg
                }
            }
        }
    }

    Item {
        width: parent.width
        height: 36

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "Updated " + BatteryService.lastUpdatedText
            font.family: Theme.fontJp
            font.pixelSize: 12
            color: Theme.fgMuted
        }

        Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 112
            height: 34
            radius: 9
            color: bRelMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
            border.width: 1
            border.color: Theme.cardBorder

            Text {
                anchors.centerIn: parent
                text: "Refresh"
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fg
            }

            MouseArea {
                id: bRelMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: BatteryService.refresh()
            }
        }
    }

    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: "Estimated remaining time varies with usage."
        font.family: Theme.fontJp
        font.pixelSize: 12
        color: Theme.fgMuted
    }
}
