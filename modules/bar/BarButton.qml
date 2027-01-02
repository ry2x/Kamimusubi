import QtQuick
import "../../core"

// Penpot 31 / Statusbar Interaction States:
// Priority: data -> semantic state -> opened (#3c4d64 + left bar) -> hover (#364152) / pressed (#465367) -> focus (#7c9fc6 2px)
Rectangle {
    id: root

    property bool active: false
    property bool disabled: false
    property bool showActiveBar: true
    property bool hovered: mouseArea.containsMouse
    property bool pressedInside: mouseArea.pressed && mouseArea.containsMouse
    property alias acceptedButtons: mouseArea.acceptedButtons

    // Optional rich tooltip (Penpot 31 / 33: 350ms delay, informational only)
    property string tooltipScreen: ""
    property string tooltipIcon: ""
    property string tooltipTitle: ""
    property string tooltipBody: ""
    property string tooltipFooter: ""

    default property alias content: contentContainer.data

    signal clicked(var mouse)
    signal wheelScrolled(var wheel)

    function _anchorY() {
        const pt = mapToItem(null, 0, height / 2);
        return pt ? pt.y : 0;
    }

    function _triggerTooltip() {
        if (!tooltipTitle && !tooltipBody)
            return;
        ShellState.requestTooltip(tooltipScreen, _anchorY(), tooltipTitle, tooltipBody, tooltipFooter, root, tooltipIcon);
    }

    function _syncTooltip() {
        if (hovered && (tooltipTitle || tooltipBody))
            ShellState.updateTooltip(root, tooltipScreen, _anchorY(), tooltipTitle, tooltipBody, tooltipFooter, tooltipIcon);
    }

    onTooltipIconChanged: _syncTooltip()
    onTooltipTitleChanged: _syncTooltip()
    onTooltipBodyChanged: _syncTooltip()
    onTooltipFooterChanged: _syncTooltip()
    Component.onDestruction: ShellState.cancelTooltip(root)

    width: Config.barInnerWidth
    height: 36
    radius: 8
    opacity: disabled ? 0.48 : 1.0
    color: {
        if (disabled)
            return hovered ? Theme.withAlpha(Theme.fg, 0.06) : "transparent";
        if (pressedInside)
            return Theme.pressedSurface;
        if (active)
            return Theme.activeSurface;
        if (hovered)
            return Theme.hoverSurface;
        return "transparent";
    }
    border.width: activeFocus ? 2 : 0
    border.color: Theme.focusRing

    Behavior on color {
        ColorAnimation {
            duration: 110
        }
    }

    // Left accent bar while panel is expanded (Penpot 31 / NC: 2px wide, flush left, 50% of module height)
    Rectangle {
        visible: root.active && root.showActiveBar
        width: 2
        height: Math.max(12, Math.round(root.height * 0.5))
        radius: 1
        color: Theme.accent
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
    }

    Item {
        id: contentContainer
        anchors.fill: parent
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.disabled ? Qt.ForbiddenCursor : Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton

        onContainsMouseChanged: {
            if (containsMouse)
                root._triggerTooltip();
            else
                ShellState.cancelTooltip(root);
        }

        // Commit on release inside bounds; cancel if released outside (Penpot 31: 押下)
        onReleased: mouse => {
            if (!root.disabled && containsMouse) {
                ShellState.hideTooltip();
                root.clicked(mouse);
            }
        }
        onWheel: wheel => {
            if (!root.disabled)
                root.wheelScrolled(wheel);
        }
    }
}
