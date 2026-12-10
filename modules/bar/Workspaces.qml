import QtQuick
import Quickshell.Hyprland
import "../../core"

// Penpot 34 / Statusbar Workspaces — Vertical dot indicators (8x8 inactive, 10x10 active accent)
// 3-tier density: Regular (all), Compact (5 around active), Minimal (3 around active)
Item {
    id: root

    required property string monitorName
    property string densityMode: "regular" // "regular" | "compact" | "minimal"

    readonly property var monitorWorkspaces: {
        const list = [];
        const all = Hyprland.workspaces.values;
        for (let i = 0; i < all.length; i++) {
            const ws = all[i];
            if (!ws || ws.id < 0)
                continue;
            if (ws.monitor && ws.monitor.name === root.monitorName)
                list.push(ws);
        }
        list.sort((a, b) => a.id - b.id);

        const maxVisible = densityMode === "minimal" ? 3 : (densityMode === "compact" ? 5 : 10);
        if (list.length <= maxVisible)
            return list;

        let activeIdx = list.findIndex(w => w.active);
        if (activeIdx < 0) activeIdx = 0;
        let start = Math.max(0, activeIdx - Math.floor(maxVisible / 2));
        if (start + maxVisible > list.length)
            start = Math.max(0, list.length - maxVisible);
        return list.slice(start, start + maxVisible);
    }

    width: Config.barInnerWidth
    implicitHeight: wsColumn.implicitHeight

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: wheel => {
            if (wheel.angleDelta.y > 0)
                Hyprland.dispatch('hl.dsp.focus({ workspace = "m-1" })');
            else if (wheel.angleDelta.y < 0)
                Hyprland.dispatch('hl.dsp.focus({ workspace = "m+1" })');
        }
    }

    Column {
        id: wsColumn
        width: parent.width
        spacing: 0

        Repeater {
            model: root.monitorWorkspaces

            delegate: BarButton {
                id: pill
                required property var modelData

                readonly property bool isActive: modelData.active
                readonly property bool isUrgent: modelData.urgent
                readonly property int winCount: modelData.toplevels ? modelData.toplevels.values.length : 0

                width: Config.barInnerWidth
                height: 24
                radius: 8
                active: false
                showActiveBar: false

                tooltipScreen: root.monitorName
                tooltipTitle: "Workspace " + (modelData.name || modelData.id)
                tooltipBody: winCount + (winCount === 1 ? " window" : " windows") + (isActive ? " · Active" : "")
                tooltipFooter: isActive ? "Current workspace" : "Click to switch"

                onClicked: {
                    const wsName = String(modelData.name || modelData.id || "").replace(/["\\]/g, "");
                    if (wsName.length > 0)
                        Hyprland.dispatch('hl.dsp.focus({ workspace = "' + wsName + '" })');
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: pill.isActive ? 10 : 8
                    height: pill.isActive ? 10 : 8
                    radius: width / 2
                    color: {
                        if (pill.isUrgent)
                            return Theme.criticalFg;
                        if (pill.isActive)
                            return Theme.accent;
                        if (pill.hovered)
                            return Theme.fg;
                        return winCount > 0 ? Theme.withAlpha(Theme.fgMuted, 0.85) : Theme.withAlpha(Theme.fgMuted, 0.45);
                    }

                    Behavior on width {
                        NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                    }
                    Behavior on height {
                        NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                    }
                    Behavior on color {
                        ColorAnimation { duration: 130 }
                    }
                }
            }
        }
    }
}
