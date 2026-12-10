pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../core"

// Penpot 20 / 40 / 45 Capture & Screen Recording Service (Screenshots via hyprcrop, Recording via wf-recorder)
Singleton {
    id: root

    property bool recording: false
    property int elapsedSeconds: 0
    property string recordingTarget: ""

    // Penpot 45: Recording save failure state (recording state & file state tracked independently)
    property bool saveError: false
    property string saveErrorRecordingState: "" // "Stopped" | "Running"
    property string saveErrorFileState: ""      // "Temp file preserved" | "Status unverified"
    property string lastOutputDir: Config.recorderSavePath

    readonly property string elapsedText: {
        const m = Math.floor(elapsedSeconds / 60);
        const s = elapsedSeconds % 60;
        return m + ":" + String(s).padStart(2, "0");
    }

    readonly property string elapsedPadded: {
        const m = Math.floor(elapsedSeconds / 60);
        const s = elapsedSeconds % 60;
        return String(m).padStart(2, "0") + ":" + String(s).padStart(2, "0");
    }

    function clearSaveError() {
        saveError = false;
        saveErrorRecordingState = "";
        saveErrorFileState = "";
    }

    function openOutputFolder() {
        Quickshell.execDetached(["xdg-open", lastOutputDir]);
    }

    function _runHyprcrop(mode) {
        ShellState.closePanels();
        Quickshell.execDetached(["bash", "-c", "sleep 0.18; exec hyprcrop \"$1\"", "--", mode]);
    }

    // Penpot 20: Screenshot Crop / Freeze / Monitor via hyprcrop
    function screenshotRegion() {
        _runHyprcrop("crop");
    }

    function screenshotFreeze() {
        _runHyprcrop("freeze");
    }

    function screenshotFull() {
        _runHyprcrop("monitor");
    }

    // Penpot 20: Screen Record Region
    function toggleRecord(withAudio) {
        if (recording) {
            stopRecord();
            return;
        }
        clearSaveError();
        ShellState.closePanels();
        elapsedSeconds = 0;
        recordingTarget = "Selection";
        recording = true;
        ShellState.recordingActive = true;
        const useAudio = (withAudio === undefined) ? Config.recorderRecordAudio : !!withAudio;
        const outDir = Config.recorderSavePath || (Config.homeDir + "/Videos/recordings");
        const fmt = Config.recorderFilenameFormat || "recording_%Y-%m-%d_%H.%M.%S.mp4";
        const audioSrc = Config.recorderAudioSource || "system";
        lastOutputDir = outDir;
        recordProc.command = ["bash", "-c",
            "sleep 0.2; dir=\"$1\"; fmt=\"$2\"; use_audio=\"$3\"; audio_src=\"$4\"; mkdir -p \"$dir\"; " +
            "file=\"$dir/$(date +\"$fmt\")\"; " +
            "geom=$(slurp) || { echo 'CANCELLED'; exit 0; }; " +
            "audio_opt=(); " +
            "if [ \"$use_audio\" = '1' ]; then " +
            "  if [ \"$audio_src\" = 'mic' ]; then " +
            "    src=$(pactl get-default-source 2>/dev/null || true); [ -n \"$src\" ] && audio_opt=(\"--audio=$src\"); " +
            "  else " +
            "    sink=$(pactl get-default-sink 2>/dev/null || true); [ -n \"$sink\" ] && audio_opt=(\"--audio=${sink}.monitor\"); " +
            "  fi; " +
            "fi; " +
            "wf-recorder --pixel-format yuv420p \"${audio_opt[@]}\" -g \"$geom\" -f \"$file\"; " +
            "if [ -s \"$file\" ]; then " +
            "  notify-send -a 'Kamimusubi' 'Recording saved' \"$(basename \"$file\")\"; exit 0; " +
            "else " +
            "  echo 'SAVE_FAIL_TEMP'; exit 2; " +
            "fi",
            "--", outDir, fmt, useAudio ? "1" : "0", audioSrc
        ];
        recordProc.running = true;
    }

    // Penpot 20: Screen Record Monitor (focused monitor)
    function startRecordMonitor(withAudio) {
        if (recording) {
            stopRecord();
            return;
        }
        clearSaveError();
        const mon = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        ShellState.closePanels();
        elapsedSeconds = 0;
        recordingTarget = mon ? (mon + " · Full screen") : "Full screen";
        recording = true;
        ShellState.recordingActive = true;
        const useAudio = (withAudio === undefined) ? Config.recorderRecordAudio : !!withAudio;
        const outDir = Config.recorderSavePath || (Config.homeDir + "/Videos/recordings");
        const fmt = Config.recorderFilenameFormat || "recording_%Y-%m-%d_%H.%M.%S.mp4";
        const audioSrc = Config.recorderAudioSource || "system";
        lastOutputDir = outDir;
        recordProc.command = ["bash", "-c",
            "sleep 0.2; dir=\"$1\"; fmt=\"$2\"; use_audio=\"$3\"; audio_src=\"$4\"; mon=\"$5\"; mkdir -p \"$dir\"; " +
            "file=\"$dir/$(date +\"$fmt\")\"; " +
            "audio_opt=(); " +
            "if [ \"$use_audio\" = '1' ]; then " +
            "  if [ \"$audio_src\" = 'mic' ]; then " +
            "    src=$(pactl get-default-source 2>/dev/null || true); [ -n \"$src\" ] && audio_opt=(\"--audio=$src\"); " +
            "  else " +
            "    sink=$(pactl get-default-sink 2>/dev/null || true); [ -n \"$sink\" ] && audio_opt=(\"--audio=${sink}.monitor\"); " +
            "  fi; " +
            "fi; " +
            "mon_opt=(); [ -n \"$mon\" ] && mon_opt=(\"-o\" \"$mon\"); " +
            "wf-recorder --pixel-format yuv420p \"${audio_opt[@]}\" \"${mon_opt[@]}\" -f \"$file\"; " +
            "if [ -s \"$file\" ]; then " +
            "  notify-send -a 'Kamimusubi' 'Recording saved' \"$(basename \"$file\")\"; exit 0; " +
            "else " +
            "  echo 'SAVE_FAIL_TEMP'; exit 2; " +
            "fi",
            "--", outDir, fmt, useAudio ? "1" : "0", audioSrc, mon
        ];
        recordProc.running = true;
    }

    function stopRecord() {
        Quickshell.execDetached(["pkill", "-INT", "wf-recorder"]);
    }

    Timer {
        interval: 1000
        running: root.recording
        repeat: true
        onTriggered: root.elapsedSeconds++
    }

    Process {
        id: recordProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const out = this.text.trim();
                if (out === "SAVE_FAIL_TEMP") {
                    root.saveError = true;
                    root.saveErrorRecordingState = "Stopped";
                    root.saveErrorFileState = "Temp file preserved";
                }
            }
        }
        onExited: code => {
            root.recording = false;
            ShellState.recordingActive = false;
            if (code !== 0 && !root.saveError) {
                root.saveError = true;
                root.saveErrorRecordingState = "Stopped";
                root.saveErrorFileState = "Status unverified";
            }
        }
    }
}
