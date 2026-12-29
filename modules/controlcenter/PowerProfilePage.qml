pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Services.UPower
import "../../core"
import "../common"

// Penpot 38 / 電源モード (Power Profile Subpage)
Column {
    id: root

    signal back()

    readonly property var profiles: {
        const list = [];
        if (PowerProfiles.hasPerformanceProfile) {
            list.push({
                id: PowerProfile.Performance,
                icon: "zap",
                title: "Performance",
                desc: "Prioritize maximum performance"
            });
        }
        list.push({
            id: PowerProfile.Balanced,
            icon: "gauge",
            title: "Balanced",
            desc: "Balance performance and power"
        });
        list.push({
            id: PowerProfile.PowerSaver,
            icon: "leaf",
            title: "Power Saver",
            desc: "Reduce power consumption"
        });
        return list;
    }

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
                text: "Power Mode"
                font.family: Theme.fontJp
                font.pixelSize: 19
                font.weight: Font.DemiBold
                color: Theme.fg
            }
            Text {
                text: "Select from available profiles"
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fgMuted
            }
        }
    }

    Repeater {
        model: root.profiles

        delegate: Rectangle {
            id: profileItem
            required property var modelData
            readonly property bool selected: PowerProfiles.profile === modelData.id

            width: root.width
            height: 56
            radius: 12
            color: selected ? Theme.activeSurface : (pMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface)
            border.width: 1
            border.color: selected ? Theme.focusRing : Theme.cardBorder

            Row {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 12

                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: profileItem.modelData.icon
                    size: 16
                    color: profileItem.selected ? Theme.accentSubtle : Theme.fgMuted
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 56
                    spacing: 2

                    Text {
                        text: profileItem.modelData.title
                        font.family: Theme.fontJp
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    Text {
                        text: profileItem.selected ? "Active" : profileItem.modelData.desc
                        font.family: Theme.fontJp
                        font.pixelSize: 12
                        color: profileItem.selected ? Theme.accentSubtle : Theme.fgMuted
                    }
                }

                LucideIcon {
                    visible: profileItem.selected
                    anchors.verticalCenter: parent.verticalCenter
                    name: "check"
                    size: 16
                    color: Theme.accentSubtle
                }
            }

            MouseArea {
                id: pMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    PowerProfiles.profile = profileItem.modelData.id;
                    ShellState.showPowerProfileOsd(profileItem.modelData.icon, profileItem.modelData.title, profileItem.modelData.id === PowerProfile.Performance);
                }
            }
        }
    }

    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: "Only profiles supported by this system are shown."
        font.family: Theme.fontJp
        font.pixelSize: 12
        color: Theme.fgMuted
    }
}
