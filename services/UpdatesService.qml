pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Penpot 39 / 40 System Updates Service (with post-updater auto-reload)
Singleton {
    id: root

    property int count: 0
    property bool checking: false
    property bool checkFailed: false
    property string lastCheckedText: ""
    property var packages: []
    property bool updaterRunning: updaterProc.running

    function refresh() {
        if (checkProc.running)
            return;
        checking = true;
        retryTimer.stop();
        checkProc.running = true;
    }

    function launchUpdate() {
        const cmd = (Config.appUpdateManager || "").trim();
        if (!cmd)
            return;
        if (updaterProc.running)
            return;
        updaterProc.command = Config.appCommand(["bash", "-c", "exec " + cmd]);
        updaterProc.running = true;
    }

    Process {
        id: updaterProc
        running: false
        onExited: (code, status) => {
            // Auto-reload update count immediately after updater exits (matches Rystal-shell)
            postUpdateTimer.restart();
        }
    }

    Timer {
        id: postUpdateTimer
        interval: 400
        repeat: false
        onTriggered: root.refresh()
    }

    Process {
        id: checkProc
        command: ["bash", "-c",
            "ok=0; out=''; " +
            "if command -v checkupdates >/dev/null 2>&1; then " +
            "  r=$(timeout 15 checkupdates 2>/dev/null); rc=$?; " +
            "  if [ $rc -eq 0 ] || [ $rc -eq 2 ]; then ok=1; [ -n \"$r\" ] && out+=\"$r\"$'\\n'; fi; " +
            "fi; " +
            "if command -v paru >/dev/null 2>&1; then " +
            "  r=$(timeout 15 paru -Qua 2>/dev/null); rc=$?; " +
            "  if [ $rc -eq 0 ] || [ $rc -eq 1 ]; then ok=1; [ -n \"$r\" ] && out+=\"$r\"$'\\n'; fi; " +
            "fi; " +
            "if [ $ok -eq 0 ]; then exit 1; fi; " +
            "printf '%s' \"$out\" | awk 'NF' | sort -u"
        ]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root._pendingOut = this.text;
            }
        }
        onExited: code => {
            root.checking = false;
            if (code === 0) {
                const lines = (root._pendingOut || "").trim().split("\n").filter(l => l.length > 0);
                root.packages = lines;
                root.count = lines.length;
                root.checkFailed = false;
                root.lastCheckedText = Qt.formatDateTime(new Date(), "HH:mm:ss");
                retryTimer.stop();
            } else {
                // Penpot 40: keep previously known count/packages, schedule retry in 60s
                root.checkFailed = true;
                retryTimer.restart();
            }
        }
    }

    property string _pendingOut: ""

    Timer {
        interval: 5000
        running: true
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        interval: 30 * 60 * 1000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

    Timer {
        id: retryTimer
        interval: 60 * 1000
        repeat: false
        onTriggered: root.refresh()
    }
}
