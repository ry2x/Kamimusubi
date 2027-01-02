pragma ComponentBehavior: Bound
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
        if (activeIdx < 0)
            activeIdx = 0;
        let start = Math.max(0, activeIdx - Math.floor(maxVisible / 2));
        if (start + maxVisible > list.length)
            start = Math.max(0, list.length - maxVisible);
        return list.slice(start, start + maxVisible);
    }

    width: Config.barInnerWidth
    implicitHeight: wsColumn.implicitHeight

    readonly property int activeIndex: {
        for (let i = 0; i < monitorWorkspaces.length; i++) {
            if (monitorWorkspaces[i] && monitorWorkspaces[i].active)
                return i;
        }
        return -1;
    }

    property bool _ready: false
    property int _lastActiveIndex: -1
    property real _stretchTargetH: 17

    Component.onCompleted: {
        _lastActiveIndex = activeIndex;
        Qt.callLater(() => {
            root._ready = true;
        });
    }

    onActiveIndexChanged: {
        const prev = _lastActiveIndex;
        _lastActiveIndex = activeIndex;
        if (_ready && prev >= 0 && activeIndex >= 0 && activeIndex !== prev) {
            const steps = Math.min(3, Math.abs(activeIndex - prev));
            _stretchTargetH = 15 + steps * 2;
            stretchAnim.restart();
        }
    }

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
            model: root.monitorWorkspaces.length

            delegate: BarButton {
                id: pill
                required property int index

                readonly property var ws: index >= 0 && index < root.monitorWorkspaces.length ? root.monitorWorkspaces[index] : null
                readonly property bool isActive: !!(ws && ws.active)
                readonly property bool isUrgent: !!(ws && ws.urgent)
                readonly property int winCount: (ws && ws.toplevels && ws.toplevels.values) ? ws.toplevels.values.length : 0

                width: Config.barInnerWidth
                height: 24
                radius: 8
                active: false
                showActiveBar: false

                tooltipScreen: root.monitorName
                tooltipIcon: isActive ? "circle-dot" : "circle"
                tooltipTitle: ws ? ("Workspace " + (ws.name || ws.id)) : ""
                tooltipBody: winCount + (winCount === 1 ? " window" : " windows") + (isActive ? " · Active" : "")
                tooltipFooter: isActive ? "Current workspace" : "Click to switch"

                onClicked: {
                    if (!ws)
                        return;
                    const wsName = String(ws.name || ws.id || "").replace(/["\\]/g, "");
                    if (wsName.length > 0)
                        Hyprland.dispatch('hl.dsp.focus({ workspace = "' + wsName + '" })');
                }

                onWheelScrolled: wheel => {
                    if (wheel.angleDelta.y > 0)
                        Hyprland.dispatch('hl.dsp.focus({ workspace = "m-1" })');
                    else if (wheel.angleDelta.y < 0)
                        Hyprland.dispatch('hl.dsp.focus({ workspace = "m+1" })');
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 8
                    height: 8
                    radius: 4
                    opacity: pill.isActive ? 0.0 : 1.0
                    scale: pill.hovered && !pill.isActive ? 1.18 : 1.0
                    color: {
                        if (pill.isUrgent)
                            return Theme.criticalFg;
                        if (pill.hovered)
                            return Theme.fg;
                        return pill.winCount > 0 ? Theme.withAlpha(Theme.fgMuted, 0.85) : Theme.withAlpha(Theme.fgMuted, 0.45);
                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 120
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on scale {
                        NumberAnimation {
                            duration: 150
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on color {
                        ColorAnimation {
                            duration: 150
                        }
                    }
                }
            }
        }
    }

    // Rystal-shell style elastic sliding & stretching active workspace indicator dot
    Rectangle {
        id: activeDot

        property real centerY: root.activeIndex >= 0 ? (root.activeIndex * 24 + 12) : 12
        property real dotWidth: 10
        property real dotHeight: 10

        visible: root.activeIndex >= 0
        z: 5
        width: dotWidth
        height: dotHeight
        radius: Math.min(width, height) / 2
        anchors.horizontalCenter: parent.horizontalCenter
        y: centerY - height * 0.5
        color: {
            const ws = root.activeIndex >= 0 ? root.monitorWorkspaces[root.activeIndex] : null;
            return (ws && ws.urgent) ? Theme.criticalFg : Theme.accent;
        }

        Behavior on centerY {
            enabled: root._ready
            NumberAnimation {
                duration: 360
                easing.type: Easing.OutBack
                easing.overshoot: 1.45
            }
        }

        Behavior on color {
            ColorAnimation {
                duration: 150
            }
        }

        SequentialAnimation {
            id: stretchAnim

            ParallelAnimation {
                NumberAnimation {
                    target: activeDot
                    property: "dotHeight"
                    to: root._stretchTargetH
                    duration: 95
                    easing.type: Easing.OutQuad
                }
                NumberAnimation {
                    target: activeDot
                    property: "dotWidth"
                    to: 8.5
                    duration: 95
                    easing.type: Easing.OutQuad
                }
            }

            ParallelAnimation {
                NumberAnimation {
                    target: activeDot
                    property: "dotHeight"
                    to: 10
                    duration: 210
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: activeDot
                    property: "dotWidth"
                    to: 10
                    duration: 210
                    easing.type: Easing.OutCubic
                }
            }
        }
    }
}
