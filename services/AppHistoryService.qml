pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// App launcher frecency history with 0.99 per-launch aging (ported from Rystal-shell ApplicationHistory)
Singleton {
    id: root

    readonly property int maxEntries: 100
    readonly property real agingFactor: 0.99

    property int revision: 0
    property var _scores: ({})
    property bool _savePending: false
    readonly property bool saving: saveProc.running || _savePending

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
            return;

        const next = {};
        const prev = _scores || {};
        const keys = Object.keys(prev);
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            const v = prev[k];
            if (typeof v === "number" && isFinite(v) && v > 0) {
                next[k] = v * agingFactor;
            }
        }
        next[key] = (next[key] || 0) + 1.0;

        _scores = _trimScores(next);
        revision += 1;
        _scheduleSave();
    }

    function _scheduleSave() {
        if (saveProc.running) {
            _savePending = true;
            return;
        }
        _savePending = false;
        const payload = JSON.stringify({
            version: 2,
            scores: _scores
        });
        saveProc.command = [
            "bash", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && tmp=\"$1.tmp.$$\" && printf '%s\\n' \"$2\" > \"$tmp\" && mv -f \"$tmp\" \"$1\"",
            "--",
            Config.appHistoryPath,
            payload
        ];
        saveProc.running = true;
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
        watchChanges: false
        printErrors: false
        onLoaded: root._loadJson(text())
    }

    Process {
        id: saveProc
        onExited: (code, status) => {
            if (code !== 0)
                console.warn("Kamimusubi AppHistoryService: failed to save history (exit " + code + ")");
            if (root._savePending)
                root._scheduleSave();
        }
    }
}
