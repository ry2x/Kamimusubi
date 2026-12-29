pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland
import "../../core"
import "../../services"
import "../common"

// Penpot 38 / Display & Brightness & Penpot 40 / Unsupported (with All monitors selector)
Column {
    id: root

    signal back()

    readonly property string focusedName: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""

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
            width: parent.width - 92
            Text {
                text: "Display & Brightness"
                font.family: Theme.fontJp
                font.pixelSize: 19
                font.weight: Font.DemiBold
                color: Theme.fg
            }
            Text {
                width: parent.width
                elide: Text.ElideRight
                text: {
                    if (BrightnessService.isAllSelected)
                        return "All monitors · " + BrightnessService.supportedMonitorCount + " supported";
                    if (BrightnessService.selectedMonitorName)
                        return BrightnessService.selectedMonitorName + (BrightnessService.selectedMonitorName === root.focusedName ? " · Current monitor" : "");
                    return "Detecting monitors…";
                }
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fgMuted
            }
        }

        IconButton {
            iconName: "refresh-cw"
            iconSize: 15
            onClicked: BrightnessService.refresh()
        }
    }

    // Selected Target Card (All monitors OR specific monitor)
    Rectangle {
        visible: BrightnessService.isAllSelected || !!BrightnessService.activeMonitorInfo
        width: parent.width
        height: 54
        radius: 12
        color: Theme.activeSurface
        border.width: 1
        border.color: Theme.focusRing

        Row {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 10

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: "monitor"
                size: 16
                color: Theme.accentSubtle
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 54
                spacing: 2

                Text {
                    text: BrightnessService.selectedMonitorName
                    font.family: Theme.fontUi
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }

                Text {
                    text: {
                        if (BrightnessService.isAllSelected) {
                            if (!BrightnessService.available)
                                return "No supported monitors";
                            return BrightnessService.supportedMonitorCount
                                + (BrightnessService.supportedMonitorCount === 1 ? " monitor · Selected" : " monitors · Selected");
                        }
                        const isFoc = BrightnessService.selectedMonitorName === root.focusedName;
                        if (!BrightnessService.selectedSupported)
                            return (isFoc ? "Current monitor · " : "") + "Unsupported";
                        return (isFoc ? "Current monitor · " : "") + "Selected";
                    }
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: BrightnessService.selectedSupported ? Theme.accentSubtle : Theme.criticalFg
                }
            }

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: "check"
                size: 15
                color: Theme.accentSubtle
            }
        }
    }

    // Brightness Slider (or unsupported notice per Penpot 40)
    CapsuleSlider {
        width: parent.width
        label: "Brightness"
        iconName: "sun"
        iconInteractive: false
        showDetailPill: true
        disabled: !BrightnessService.selectedSupported
        value: (BrightnessService.isAllSelected ? BrightnessService.allPercent : BrightnessService.percent) / 100.0
        maxValue: 1.0
        valueText: BrightnessService.selectedSupported
            ? ((BrightnessService.isAllSelected ? BrightnessService.allPercent : BrightnessService.percent) + "%")
            : "—"
        onMoved: v => {
            const pct = Math.round(v * 100);
            BrightnessService.setPercent(pct);
            ShellState.showBrightnessOsd(pct);
        }
    }

    Text {
        visible: !BrightnessService.selectedSupported
        width: parent.width
        wrapMode: Text.WordWrap
        text: "Brightness control is not supported on this monitor. Select another supported monitor to adjust brightness."
        font.family: Theme.fontJp
        font.pixelSize: 12
        color: Theme.fgMuted
    }

    Text {
        visible: BrightnessService.monitors.length > 1
        text: "Monitors"
        font.family: Theme.fontJp
        font.pixelSize: 13
        font.weight: Font.DemiBold
        color: Theme.fgMuted
    }

    // "All monitors" selectable option when an individual monitor is currently selected
    Rectangle {
        visible: BrightnessService.monitors.length > 1 && !BrightnessService.isAllSelected
        width: root.width
        height: 52
        radius: 12
        color: allMonMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Row {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 10

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: "monitor"
                size: 16
                color: BrightnessService.available ? Theme.fg : Theme.fgMuted
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 70
                spacing: 2

                Text {
                    text: "All monitors"
                    font.family: Theme.fontUi
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }

                Text {
                    text: BrightnessService.available
                        ? (BrightnessService.supportedMonitorCount + " supported · " + BrightnessService.allPercent + "%")
                        : "Brightness unsupported"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }
            }
        }

        MouseArea {
            id: allMonMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: BrightnessService.selectMonitor("__all__")
        }
    }

    Repeater {
        model: BrightnessService.monitors

        delegate: Rectangle {
            id: monitorItem
            required property var modelData
            readonly property bool isSelected: !BrightnessService.isAllSelected && modelData.name === BrightnessService.selectedMonitorName

            visible: !isSelected
            width: root.width
            height: 52
            radius: 12
            color: monMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
            border.width: 1
            border.color: Theme.cardBorder

            Row {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "monitor"
                    size: 16
                    color: monitorItem.modelData.supported ? Theme.fg : Theme.fgMuted
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 70
                    spacing: 2

                    Text {
                        text: monitorItem.modelData.name
                        font.family: Theme.fontUi
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    Text {
                        text: monitorItem.modelData.supported
                            ? ((monitorItem.modelData.name === root.focusedName ? "Current monitor · " : "") + monitorItem.modelData.percent + "%")
                            : "Brightness unsupported"
                        font.family: Theme.fontJp
                        font.pixelSize: 12
                        color: Theme.fgMuted
                    }
                }
            }

            MouseArea {
                id: monMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: BrightnessService.selectMonitor(monitorItem.modelData.name)
            }
        }
    }

    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: BrightnessService.isAllSelected
            ? "Brightness applies to all supported monitors."
            : "Brightness applies only to the selected monitor."
        font.family: Theme.fontJp
        font.pixelSize: 12
        color: Theme.fgMuted
    }
}
