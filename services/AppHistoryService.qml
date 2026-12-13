pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// App launcher frecency history with 0.99 per-launch aging (ported from Rystal-shell ApplicationHistory)
Singleton {
    id: root

    readonly property int maxEntries: 100

    property int revision: 0
    property var _scores: ({})
    property var _pending: []
    readonly property bool saving: saveProc.running || _pending.length > 0

    function normalizeKey(raw) {
        if (!raw)
            return "";
        const s = String(raw).trim();
        return s.endsWith(".desktop") ? s.slice(0, -8) : s;
    }

    function keyForEntry(entry) {
        if (!entry)
            return "";
        return normalizeKey(entry.id || entry.execString || entry.name || "");
    }

    function getScore(entry) {
        const key = keyForEntry(entry);
        if (!key)
            return 0;
        const val = _scores[key];
        return (typeof val === "number" && isFinite(val) && val > 0) ? val : 0;
    }

    function _trimScores(map) {
        const entries = Object.entries(map)
            .filter(pair => pair[0] && typeof pair[1] === "number" && isFinite(pair[1]) && pair[1] > 0.0001)
            .sort((a, b) => b[1] - a[1])
            .slice(0, maxEntries);
        const out = {};
        for (let i = 0; i < entries.length; i++) {
            out[entries[i][0]] = entries[i][1];
        }
        return out;
    }

    function recordLaunch(entry) {
        const key = keyForEntry(entry);
        if (!key)
            return false;
        _pending = _pending.concat([key]);
        _flush();
        return true;
    }

    // Send only new launches. A different process may already have updated the file.
    function _flush() {
        if (saveProc.running || !_pending.length)
            return;
        saveProc.exec(["python3", Quickshell.shellPath("scripts/app-history.py"),
                       Config.appHistoryPath].concat(_pending));
        _pending = [];
    }

    function _loadJson(raw) {
        if (!raw || raw.trim().length === 0)
            return;
        try {
            const parsed = JSON.parse(raw);
            if (!parsed || typeof parsed !== "object")
                return;
            const rawScores = (parsed.version === 2 && parsed.scores && typeof parsed.scores === "object")
                ? parsed.scores
                : parsed;
            const normalized = {};
            const keys = Object.keys(rawScores);
            for (let i = 0; i < keys.length; i++) {
                const nk = normalizeKey(keys[i]);
                const val = rawScores[keys[i]];
                if (nk && typeof val === "number" && isFinite(val) && val > 0) {
                    normalized[nk] = (normalized[nk] || 0) + val;
                }
            }
            _scores = _trimScores(normalized);
            revision += 1;
        } catch (err) {
            console.warn("Kamimusubi AppHistoryService: failed to parse history:", err);
        }
    }

    FileView {
        id: historyFile
        path: Config.appHistoryPath
        watchChanges: true
        printErrors: false
        onLoaded: root._loadJson(text())
        onFileChanged: reload()
    }

    Process {
        id: saveProc
        onExited: (code, status) => {
            if (code !== 0)
                console.warn("Kamimusubi AppHistoryService: failed to save history (exit " + code + ")");
            root._flush();
        }
    }
}
