import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../core"

// Penpot 33 / Statusbar Dark — Hover Tooltip (max 280px, r=12, stays visible while hovered)
PanelWindow {
    id: win

    readonly property int clampedTop: {
        const sh = screen ? screen.height : 1080;
        const h = card.implicitHeight;
        const desired = Math.round(ShellState.tooltipAnchorY - h / 2);
        return Math.max(12, Math.min(sh - h - 12, desired));
    }

    WlrLayershell.namespace: "kamimusubi-panel"
    WlrLayershell.layer: WlrLayer.Overlay

    anchors {
        left: true
        top: true
    }

    margins {
        left: 10
        top: clampedTop
    }

    implicitWidth: Math.min(280, Math.max(172, contentCol.implicitWidth + 28))
    implicitHeight: card.implicitHeight
    exclusiveZone: 0
    color: "transparent"

    Rectangle {
        id: card
        anchors.fill: parent
        implicitHeight: contentCol.implicitHeight + 24
        radius: 12
        color: Theme.standaloneSurface
        border.width: Theme.windowBorderWidth
        border.color: Theme.windowBorder

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onEntered: ShellState.tooltipHovered = true
            onExited: {
                ShellState.tooltipHovered = false;
                ShellState.cancelTooltip();
            }
        }

        Column {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 5

            Text {
                visible: text.length > 0
                width: Math.min(256, implicitWidth)
                text: ShellState.tooltipTitle
                elide: Text.ElideRight
                font.family: Theme.fontJp
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.fg
            }

            Text {
                visible: text.length > 0
                width: 256
                text: ShellState.tooltipBody
                wrapMode: Text.WordWrap
                maximumLineCount: 4
                elide: Text.ElideRight
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fgMuted
            }

            Text {
                visible: text.length > 0
                width: 256
                text: ShellState.tooltipFooter
                elide: Text.ElideRight
                font.family: Theme.fontJp
                font.pixelSize: 11
                color: Theme.accentSubtle
            }
        }
    }
}
