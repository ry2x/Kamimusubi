pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool running: false
    property bool active: false // true when state == 2 (IME active, e.g. Mozc)
    property string imName: ""

    readonly property string glyph: {
        if (!running)
            return "";
        const lower = imName.toLowerCase();
        if (active && (lower.indexOf("mozc") >= 0 || lower.indexOf("anthy") >= 0 || lower.indexOf("skk") >= 0 || lower.indexOf("kkc") >= 0))
            return "あ";
        return active ? "漢" : "A";
    }

    function refresh() {
        if (!pollProc.running)
            pollProc.running = true;
    }

    Process {
        id: pollProc
        command: ["bash", "-c",
            "st=$(fcitx5-remote 2>/dev/null || echo 0); " +
            "if [ \"$st\" = \"1\" ] || [ \"$st\" = \"2\" ]; then " +
            "  im=$(fcitx5-remote -n 2>/dev/null || true); " +
            "  printf '%s|%s\\n' \"$st\" \"$im\"; " +
            "else printf '0|\\n'; fi"
        ]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = this.text.trim().split("|");
                const st = parseInt(parts[0] || "0", 10);
                root.running = (st === 1 || st === 2);
                root.active = (st === 2);
                root.imName = parts[1] || "";
            }
        }
    }

    Timer {
        interval: 1500
        running: true
        repeat: true
        onTriggered: root.refresh()
    }
}
