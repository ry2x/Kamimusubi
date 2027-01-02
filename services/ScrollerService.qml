pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Singleton {
    id: root

    property bool isScrollingLayout: true
    // Map of monitor name -> { visible, current, total, activeTitle }
    property var monitorState: ({})

    function infoFor(monitorName) {
        return monitorState[monitorName] || {
            visible: isScrollingLayout,
            current: 0,
            total: 0,
            activeTitle: ""
        };
    }

    function toggleOverview(monitorName) {
        const safeMon = (monitorName || "").replace(/[^A-Za-z0-9._-]/g, "");
        const arg = safeMon.length > 0 ? ("toggle " + safeMon) : "toggle";
        Hyprland.dispatch('hl.plugin.scrolloverview.overview("' + arg + '")');
    }

    function refresh() {
        debounceTimer.restart();
    }

    Timer {
        id: debounceTimer
        interval: 25
        repeat: false
        onTriggered: {
            if (!clientsProc.running)
                clientsProc.running = true;
        }
    }

    Process {
        id: layoutProc
        command: ["hyprctl", "-j", "getoption", "general:layout"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(this.text);
                    root.isScrollingLayout = (obj.str === "scrolling");
                    root.refresh();
                } catch (e) {}
            }
        }
    }

    Process {
        id: clientsProc
        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const clients = JSON.parse(this.text);
                    const next = {};
                    const activeAddr = Hyprland.activeToplevel && Hyprland.activeToplevel.address ? ("0x" + Hyprland.activeToplevel.address.replace(/^0x/, "")) : "";
                    const mons = Hyprland.monitors.values;

                    for (let i = 0; i < mons.length; i++) {
                        const mon = mons[i];
                        const ws = mon.activeWorkspace;
                        if (!ws || !root.isScrollingLayout) {
                            next[mon.name] = {
                                visible: false,
                                current: 0,
                                total: 0,
                                activeTitle: ""
                            };
                            continue;
                        }
                        const wsClients = clients.filter(c => c.workspace && c.workspace.id === ws.id && !c.floating && c.mapped).sort((a, b) => (a.at[0] - b.at[0]) || (a.at[1] - b.at[1]));

                        if (wsClients.length === 0) {
                            next[mon.name] = {
                                visible: true,
                                current: 0,
                                total: 0,
                                activeTitle: ""
                            };
                            continue;
                        }
                        let idx = -1;
                        if (activeAddr) {
                            idx = wsClients.findIndex(c => c.address === activeAddr);
                        }
                        if (idx < 0) {
                            let bestHistory = 999999;
                            for (let j = 0; j < wsClients.length; j++) {
                                const h = wsClients[j].focusHistoryID;
                                if (typeof h === "number" && h >= 0 && h < bestHistory) {
                                    bestHistory = h;
                                    idx = j;
                                }
                            }
                        }
                        const activeObj = idx >= 0 ? wsClients[idx] : null;
                        next[mon.name] = {
                            visible: true,
                            current: idx >= 0 ? idx + 1 : 0,
                            total: wsClients.length,
                            activeTitle: activeObj ? (activeObj.title || activeObj.class || "") : ""
                        };
                    }
                    root.monitorState = next;
                } catch (e) {}
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event.name;
            if (name === "configreloaded") {
                if (!layoutProc.running)
                    layoutProc.running = true;
                return;
            }
            if (name === "workspace" || name === "workspacev2" || name === "focusedmon" || name === "focusedmonv2" || name === "activewindow" || name === "activewindowv2" || name === "openwindow" || name === "closewindow" || name === "movewindow" || name === "movewindowv2" || name === "changefloatingmode") {
                root.refresh();
            }
        }
    }
}
