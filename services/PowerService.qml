pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: root

    property var _capabilities: ({})
    readonly property bool checking: probe.running
    readonly property bool busy: actionProc.running
    property string _label: ""

    function refresh() {
        if (checking)
            return;
        _capabilities = ({});
        probe.running = true;
    }

    function canRun(action) {
        const state = _capabilities[action];
        return !checking && !busy && (state === "yes" || state === "challenge");
    }

    function description(action, normal) {
        if (checking)
            return "Checking availability…";
        switch (_capabilities[action]) {
        case "yes":
            return normal;
        case "challenge":
            return "Authentication required";
        case "na":
            return "Unsupported on this system";
        case "no":
            return "Permission denied";
        case "inhibited":
        case "inhibitor-blocked":
        case "challenge-inhibitor-blocked":
            return "Blocked by another app";
        case "missing":
            return "systemctl unavailable";
        case "no-locker":
            return "Session lock unavailable";
        case "no-session":
            return "Hyprland unavailable";
        default:
            return "Could not check availability";
        }
    }

    function run(action) {
        if (!action || !canRun(action.id))
            return;
        if (action.id === "lock") {
            ShellState.lockScreen();
            return;
        }
        _label = action.label;
        actionProc.exec([Config.cli, "__power", action.id]);
        ShellState.closePanels();
    }

    Process {
        id: probe
        command: [Config.cli, "__power", "check", Config.loadedShellDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const next = {};
                for (const line of this.text.trim().split("\n")) {
                    const parts = line.split(" ");
                    if (parts.length === 2)
                        next[parts[0]] = parts[1];
                }
                root._capabilities = next;
            }
        }
    }

    // The panel is unloaded when a request starts. Keep the process and
    // failure feedback in the resident shell for the entire request.
    Process {
        id: actionProc
        onExited: (code, status) => {
            if (code !== 0 || status !== 0)
                ShellState.showOsd("power", root._label, 0, "Failed", false, true);
        }
    }
}
