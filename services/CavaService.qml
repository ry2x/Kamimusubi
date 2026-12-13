pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../core"

// Real-time PipeWire Audio Spectrum Service (Penpot 24 / CC Audio Visualizer: 40 bars)
// Uses `cava` CLI if installed, otherwise captures live PipeWire default sink monitor via `scripts/audio-spectrum.py` (parec + numpy FFT).
Singleton {
    id: root

    readonly property int barCount: 40
    property bool active: false // Bound by MediaCard when a player is present
    property bool hasCava: false
    property bool _probed: false
    property var bars: []

    readonly property bool shouldRun: active && (ShellState.isPanelOpen("control-center") || ShellState.locked)
    readonly property string _defaultSinkName: Pipewire.defaultAudioSink ? (Pipewire.defaultAudioSink.name || "") : ""
    readonly property string _scriptPath: Quickshell.shellPath("scripts/audio-spectrum.py")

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

    // Re-attach monitor capture if user switches default PipeWire output sink while CC is open
    on_DefaultSinkNameChanged: {
        if (spectrumProc.running && !hasCava)
            restartTimer.restart();
    }

    Timer {
        id: restartTimer
        interval: 120
        repeat: false
    }

    Process {
        id: probeProc
        command: ["bash", "-c", "command -v cava >/dev/null 2>&1 && echo yes || echo no"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                root.hasCava = this.text.trim() === "yes";
                root._probed = true;
            }
        }
    }

    Process {
        id: spectrumProc
        command: root.hasCava
            ? ["cava", "-p", Quickshell.shellPath("scripts/cava-spectrum.conf")]
            : ["python3", root._scriptPath, String(root.barCount)]
        running: root._probed && root.shouldRun && !restartTimer.running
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
