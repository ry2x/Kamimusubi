pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Penpot 12 / Emoji Picker Service
// Loads packaged Unicode CLDR catalog (EN + JA keywords), manages MRU recents, and copies via wl-copy.
Singleton {
    id: root

    // Category definitions matching Penpot 12 / Emoji Picker tab order (0 = Recent, 1..9 = Unicode groups)
    readonly property var categories: [
        {
            id: 0,
            key: "recent",
            label: "Recently used",
            icon: "clock"
        },
        {
            id: 1,
            key: "smileys",
            label: "Smileys & emotion",
            icon: "smile"
        },
        {
            id: 2,
            key: "people",
            label: "People & body",
            icon: "hand"
        },
        {
            id: 3,
            key: "animals",
            label: "Animals & nature",
            icon: "cat"
        },
        {
            id: 4,
            key: "food",
            label: "Food & drink",
            icon: "apple"
        },
        {
            id: 5,
            key: "activities",
            label: "Activities",
            icon: "dribbble"
        },
        {
            id: 6,
            key: "travel",
            label: "Travel & places",
            icon: "plane"
        },
        {
            id: 7,
            key: "objects",
            label: "Objects",
            icon: "lightbulb"
        },
        {
            id: 8,
            key: "symbols",
            label: "Symbols",
            icon: "heart"
        },
        {
            id: 9,
            key: "flags",
            label: "Flags",
            icon: "flag"
        }
    ]

    // Default starter recents matching Penpot 12 / Dark / Browse on first launch
    readonly property var defaultRecents: ["🥰", "✨", "👍", "🔥", "🎉", "🙏", "😂", "🚀", "🌸", "💙"]
    readonly property int maxRecent: 20

    property var allEmojis: []
    property var _byGlyph: ({})
    property var _byCategory: ({})
    property var recentGlyphs: defaultRecents.slice()
    property bool loaded: false
    property bool copyInFlight: false
    property bool saveInFlight: false
    property string copyError: ""
    property var _pendingSaveQueue: []

    readonly property bool busy: copyInFlight || saveInFlight

    signal copySucceeded(string glyph)
    signal copyFailed(string message)

    readonly property string _catalogPath: Quickshell.shellPath("modules/emoji/emoji-data.json")

    function _previewKeywords(entry) {
        if (!entry || !entry.k || entry.k.length === 0)
            return "";
        const clean = [];
        for (let i = 0; i < entry.k.length; i++) {
            const w = entry.k[i];
            if (w && w.length >= 2 && /[a-zA-Z]/.test(w))
                clean.push(w);
            if (clean.length >= 4)
                break;
        }
        if (clean.length === 0)
            return entry.k.slice(0, 4).join(", ");
        return clean.join(", ");
    }

    function _loadCatalogText(raw) {
        if (!raw || raw.trim().length === 0)
            return;
        try {
            const parsed = JSON.parse(raw);
            if (!Array.isArray(parsed))
                return;
            const list = [];
            const map = {};
            const cats = {};
            for (let c = 1; c <= 9; c++)
                cats[c] = [];
            for (let i = 0; i < parsed.length; i++) {
                const it = parsed[i];
                if (!it || !it.e || !it.n)
                    continue;
                const kws = Array.isArray(it.k) ? it.k : [];
                const jws = Array.isArray(it.j) ? it.j : [];
                const nameLower = it.n.toLowerCase();
                const enHay = (nameLower + " " + kws.join(" ").toLowerCase());
                const jaHay = jws.join(" ").toLowerCase();
                const obj = {
                    emoji: it.e,
                    name: it.n,
                    unicode: it.u || "",
                    category: it.c || 1,
                    keywords: kws,
                    jaKeywords: jws,
                    keywordsDisplay: _previewKeywords(it),
                    _nameLower: nameLower,
                    _enHay: enHay,
                    _jaHay: jaHay,
                    _unicodeLower: (it.u || "").toLowerCase()
                };
                list.push(obj);
                map[obj.emoji] = obj;
                if (cats[obj.category])
                    cats[obj.category].push(obj);
            }
            _byGlyph = map;
            _byCategory = cats;
            allEmojis = list;
            loaded = true;
        } catch (err) {
            console.warn("Kamimusubi EmojiService: failed to parse emoji-data.json:", err);
        }
    }

    function _loadRecentText(raw) {
        if (!raw || raw.trim().length === 0) {
            recentGlyphs = defaultRecents.slice();
            return;
        }
        try {
            const data = JSON.parse(raw);
            if (data && typeof data === "object" && Array.isArray(data.recent)) {
                const valid = [];
                for (let i = 0; i < data.recent.length; i++) {
                    const g = data.recent[i];
                    if (typeof g === "string" && g.trim().length > 0)
                        valid.push(g.trim());
                }
                if (valid.length > 0) {
                    recentGlyphs = valid.slice(0, maxRecent);
                    return;
                }
            }
        } catch (err) {
            console.warn("Kamimusubi EmojiService: ignoring invalid emoji-recent.json:", err);
        }
        recentGlyphs = defaultRecents.slice();
    }

    function recentEntries() {
        const out = [];
        for (let i = 0; i < recentGlyphs.length; i++) {
            const entry = _byGlyph[recentGlyphs[i]];
            if (entry)
                out.push(entry);
        }
        return out;
    }

    function entriesForCategory(catId) {
        if (catId === 0)
            return recentEntries();
        return _byCategory[catId] || [];
    }

    function search(queryText) {
        const q = (queryText || "").trim().toLowerCase();
        if (q.length === 0)
            return [];
        const tokens = q.split(/\s+/).filter(t => t.length > 0);
        if (tokens.length === 0)
            return [];

        const recentRank = {};
        for (let r = 0; r < recentGlyphs.length; r++)
            recentRank[recentGlyphs[r]] = maxRecent - r;

        const scored = [];
        for (let i = 0; i < allEmojis.length; i++) {
            const item = allEmojis[i];
            let score = 0;
            let matchedAll = true;
            for (let t = 0; t < tokens.length; t++) {
                const tok = tokens[t];
                let tokScore = 0;
                if (item.emoji === tok) {
                    tokScore = 1000;
                } else if (item._nameLower === tok) {
                    tokScore = 600;
                } else if (item._nameLower.startsWith(tok)) {
                    tokScore = 400;
                } else if (item._nameLower.indexOf(" " + tok) >= 0) {
                    tokScore = 320;
                } else if (item._nameLower.indexOf(tok) >= 0) {
                    tokScore = 240;
                } else if (item._enHay.indexOf(tok) >= 0) {
                    tokScore = 160;
                } else if (item._jaHay.indexOf(tok) >= 0) {
                    tokScore = 220;
                } else if (item._unicodeLower.indexOf(tok) >= 0) {
                    tokScore = 100;
                } else {
                    matchedAll = false;
                    break;
                }
                score += tokScore;
            }
            if (!matchedAll)
                continue;
            // Subtle tie-breakers: shorter names and recently used emojis rank slightly higher
            if (recentRank[item.emoji])
                score += 20 + recentRank[item.emoji];
            score -= Math.min(40, item.name.length);
            scored.push({
                item: item,
                score: score,
                order: i
            });
        }

        scored.sort((a, b) => {
            if (b.score !== a.score)
                return b.score - a.score;
            return a.order - b.order;
        });

        const out = [];
        for (let j = 0; j < scored.length; j++)
            out.push(scored[j].item);
        return out;
    }

    function _recordRecent(glyph) {
        if (!glyph || glyph.length === 0)
            return;
        const next = [glyph];
        for (let i = 0; i < recentGlyphs.length; i++) {
            if (recentGlyphs[i] !== glyph && next.length < maxRecent)
                next.push(recentGlyphs[i]);
        }
        recentGlyphs = next;

        _pendingSaveQueue.push(glyph);
        if (!saveProc.running)
            _flushSaveQueue();
    }

    function _flushSaveQueue() {
        if (_pendingSaveQueue.length === 0) {
            saveInFlight = false;
            return;
        }
        const batch = _pendingSaveQueue.slice();
        _pendingSaveQueue = [];
        saveInFlight = true;
        saveProc.command = [Config.cli, "__emoji-recent", "--", Config.emojiRecentPath].concat(batch);
        saveProc.running = true;
    }

    function copyEmoji(entry) {
        const glyph = (typeof entry === "string") ? entry : (entry && entry.emoji ? entry.emoji : "");
        if (!glyph || copyInFlight)
            return false;
        copyError = "";
        copyInFlight = true;
        _recordRecent(glyph);
        copyProc.targetGlyph = glyph;
        copyProc.command = ["bash", "-c", "printf '%s' \"$1\" | wl-copy", "--", glyph];
        copyProc.running = true;
        return true;
    }

    FileView {
        id: catalogFile
        path: root._catalogPath
        watchChanges: false
        printErrors: true
        onLoaded: root._loadCatalogText(text())
    }

    FileView {
        id: recentFile
        path: Config.emojiRecentPath
        watchChanges: false
        printErrors: false
        onLoaded: root._loadRecentText(text())
        onLoadFailed: root.recentGlyphs = root.defaultRecents.slice()
    }

    Process {
        id: copyProc
        property string targetGlyph: ""
        running: false
        stderr: StdioCollector {
            onStreamFinished: {
                if (this.text && this.text.trim().length > 0)
                    copyProc._lastErr = this.text.trim();
            }
        }
        property string _lastErr: ""
        onExited: (code, status) => {
            const glyph = copyProc.targetGlyph;
            const err = copyProc._lastErr;
            copyProc._lastErr = "";
            root.copyInFlight = false;
            if (code === 0 && status === 0) {
                root.copySucceeded(glyph);
            } else {
                root.copyError = err || "Could not copy emoji to clipboard";
                root.copyFailed(root.copyError);
            }
        }
    }

    Process {
        id: saveProc
        running: false
        onExited: (code, status) => {
            if (root._pendingSaveQueue.length > 0)
                root._flushSaveQueue();
            else
                root.saveInFlight = false;
        }
    }
}
