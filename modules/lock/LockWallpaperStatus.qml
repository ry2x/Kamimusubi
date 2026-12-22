import QtQuick
import Quickshell
import Quickshell.Io
import "../../core"

// One status query for all surfaces, after the compositor confirms the lock.
Item {
    id: root

    required property bool secure
    readonly property bool active: secure && Config.initialLoadFinished && Config.lockLiveWallpaper
    property var assignments: []
    property bool refreshPending: false

    function refresh() {
        if (!active)
            return;
        if (query.running) {
            refreshPending = true;
            return;
        }
        query.running = true;
    }

    function forOutput(name) {
        if (!active || !name)
            return null;
        let wildcard = null;
        for (const entry of assignments) {
            if (!Array.isArray(entry?.outputs) || entry.ready === false ||
                    (entry.layer && entry.layer !== "background") ||
                    typeof entry.source?.path !== "string" || !entry.source.path.startsWith("/") ||
                    !["we", "video", "static"].includes(entry.source.kind))
                continue;
            if (entry.outputs.includes(name))
                return entry;
            if (entry.outputs.includes("*"))
                wildcard = entry;
        }
        return wildcard;
    }

    onActiveChanged: {
        if (active) {
            refresh();
        } else {
            assignments = [];
            refreshPending = false;
            query.running = false;
        }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() { root.refresh(); }
    }

    Process {
        id: query
        command: ["timeout", "-k", "1s", "2s", "skwd-paper-v2", "status"]
        stdout: StdioCollector { id: response }
        onExited: (code, status) => {
            if (!root.active)
                return;
            if (root.refreshPending) {
                root.refreshPending = false;
                Qt.callLater(root.refresh);
                return;
            }
            let entries;
            if (code === 0 && status === 0) {
                try {
                    entries = JSON.parse(response.text).result.assignments;
                } catch (e) {
                    console.warn("Invalid skwd wallpaper status", e);
                }
            }
            root.assignments = Array.isArray(entries) ? entries : [];
        }
    }
}
