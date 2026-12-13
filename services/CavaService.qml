pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Real-time PipeWire Audio Spectrum Service (Penpot 24 / CC Audio Visualizer: 40 bars)
// Streams live 40-band spectrum values from `cava` using the packaged raw ASCII config.
Singleton {
    id: root

    readonly property int barCount: 40
    property bool active: false // Bound by MediaCard / LockScreen when a player is present
    property var bars: []

    readonly property bool shouldRun: active && (ShellState.isPanelOpen("control-center") || ShellState.locked)

    function _zeroBars() {
        const arr = [];
        for (let i = 0; i < barCount; i++)
            arr.push(0.0);
        return arr;
    }

    Component.onCompleted: bars = _zeroBars()

    onShouldRunChanged: {
        if (!shouldRun)
            bars = _zeroBars();
    }

    Process {
        id: spectrumProc
        command: ["cava", "-p", Quickshell.shellPath("scripts/cava-spectrum.conf")]
        running: root.shouldRun
        stdout: SplitParser {
            onRead: line => {
                const parts = line.trim().split(";").filter(s => s.length > 0);
                if (parts.length < 4)
                    return;
                const next = [];
                for (let i = 0; i < root.barCount; i++) {
                    const v = i < parts.length ? (parseInt(parts[i], 10) || 0) : 0;
                    next.push(Math.max(0.0, Math.min(1.0, v / 100.0)));
                }
                root.bars = next;
            }
        }
    }
}
