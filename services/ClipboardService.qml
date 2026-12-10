pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Penpot 09 / Clipboard Service (cliphist + wl-copy, thumbnails, verified mutations & recovery states)
Singleton {
    id: root

    // Entries: [{ id, raw, preview, title, subtitle, isImage, formatLabel, sizeLabel, dimensions, metaLabel }]
    property var items: []
    property bool loading: false
    property bool available: true
    property bool unverified: false
    property bool copyInFlight: false
    property bool deleteInFlight: false
    property bool clearInFlight: false

    property string previewId: ""
    property string previewText: ""
    property int previewByteLength: 0
    property string previewImagePath: ""
    property bool previewLoading: false

    // Recovery / error state (Penpot 09 GUIDE: Recovery and input)
    property string copyError: ""
    property string deleteError: ""
    property string deleteErrorDetail: ""
    property string deleteFailedId: ""
    property string clearError: ""
    property string clearErrorDetail: ""
    property string pendingDeleteId: ""

    // On-demand 72x72 WebP image thumbnails for left list rows
    property var thumbMap: ({})
    property int thumbRevision: 0

    readonly property bool busy: copyInFlight || deleteInFlight || clearInFlight
    readonly property string runtimeCacheDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/kamimusubi-clip"
    readonly property string thumbDir: runtimeCacheDir + "/thumbs"
    readonly property string previewDir: runtimeCacheDir + "/preview"

    property bool _verifyingMutation: false
    property bool _clearModalPendingClose: false

    signal clearSucceeded()
    signal copySucceeded()

    function formatBytes(bytes) {
        if (bytes < 1024)
            return bytes + " B";
        if (bytes < 1024 * 1024)
            return (bytes / 1024).toFixed(1) + " KB";
        return (bytes / (1024 * 1024)).toFixed(1) + " MB";
    }

    function utf8ByteLength(str) {
        if (!str)
            return 0;
        let len = 0;
        for (let i = 0; i < str.length; i++) {
            const c = str.charCodeAt(i);
            if (c < 0x80) len += 1;
            else if (c < 0x800) len += 2;
            else if (c >= 0xd800 && c <= 0xdbff) { len += 4; i++; }
            else len += 3;
        }
        return len;
    }

    function classifyTextSubtitle(text) {
        const t = (text || "").trim();
        if (!t)
            return "Plain text";
        if (/^https?:\/\/\S+$/i.test(t))
            return "Text · web address";
        if (/^(?:sudo\s+)?(?:wl-copy|wl-paste|cliphist|hyprctl|systemctl|pacman|yay|paru|git|docker|npm|pnpm|cargo|python3?|bash|sh|curl|ssh|rg|fd|nvim|qs|mikahayahi)\b/.test(t)
            || (/^[a-z0-9._-]+\s+--?[a-z0-9]/i.test(t) && t.indexOf("\n") < 0)) {
            return "Text · command";
        }
        return "Plain text";
    }

    function parseLine(line) {
        const tab = line.indexOf("\t");
        if (tab < 0)
            return null;
        const id = line.slice(0, tab);
        const content = line.slice(tab + 1);

        // cliphist image format: [[ binary data 760 KiB png 2560x1440 ]]
        const imgMatch = content.match(/^\[\[\s*binary data\s+([\d.]+\s*[KMGTP]?i?B)\s+(png|jpg|jpeg|webp|bmp|gif|tiff|avif)(?:\s+(\d+)x(\d+))?\s*\]\]$/i);
        if (imgMatch) {
            const sizeLabel = imgMatch[1].trim();
            const rawFmt = imgMatch[2].toUpperCase();
            const fmtLabel = rawFmt === "JPG" ? "JPEG" : rawFmt;
            const dims = (imgMatch[3] && imgMatch[4]) ? (imgMatch[3] + " × " + imgMatch[4] + " px") : "";
            return {
                id: id,
                raw: line,
                preview: content,
                title: "Image",
                subtitle: dims ? (dims + " · " + fmtLabel) : (sizeLabel + " · " + fmtLabel),
                isImage: true,
                formatLabel: fmtLabel,
                sizeLabel: sizeLabel,
                dimensions: dims,
                metaLabel: fmtLabel + " · " + sizeLabel
            };
        }

        // Generic image fallback if binary data mentions image format in any order
        const fallbackImg = /^\[\[ binary data .*\b(png|jpg|jpeg|webp|bmp|gif|tiff|avif)\b/i.exec(content);
        if (fallbackImg) {
            const fmtLabel = fallbackImg[1].toUpperCase() === "JPG" ? "JPEG" : fallbackImg[1].toUpperCase();
            return {
                id: id,
                raw: line,
                preview: content,
                title: "Image",
                subtitle: fmtLabel,
                isImage: true,
                formatLabel: fmtLabel,
                sizeLabel: "",
                dimensions: "",
                metaLabel: fmtLabel
            };
        }

        const trimmed = content.trim();
        return {
            id: id,
            raw: line,
            preview: content,
            title: trimmed || "(empty)",
            subtitle: classifyTextSubtitle(trimmed),
            isImage: false,
            formatLabel: "Text",
            sizeLabel: "",
            dimensions: "",
            metaLabel: "Plain text"
        };
    }

    function clearErrors() {
        copyError = "";
        deleteError = "";
        deleteErrorDetail = "";
        deleteFailedId = "";
        clearError = "";
        clearErrorDetail = "";
    }

    function clearDeleteError() {
        deleteError = "";
        deleteErrorDetail = "";
        deleteFailedId = "";
    }

    function clearClearError() {
        clearError = "";
        clearErrorDetail = "";
    }

    function refresh() {
        if (listProc.running)
            return;
        _verifyingMutation = false;
        loading = true;
        clearErrors();
        listProc.running = true;
    }

    function refreshVerify() {
        if (listProc.running)
            return;
        _verifyingMutation = true;
        loading = true;
        listProc.running = true;
    }

    function thumbUrlFor(id) {
        return (id && thumbMap[id]) ? thumbMap[id] : "";
    }

    function _generateThumbnails(entries) {
        const ids = [];
        for (let i = 0; i < entries.length && ids.length < 40; i++) {
            const it = entries[i];
            if (it.isImage && !thumbMap[it.id])
                ids.push(it.id);
        }
        if (ids.length === 0)
            return;
        if (thumbProc.running)
            thumbProc.running = false;
        thumbProc.command = [
            "bash", "-c",
            "dir=\"$1\"; shift; mkdir -p \"$dir\"; " +
            "for id in \"$@\"; do " +
            "  out=\"$dir/$id.webp\"; " +
            "  if [ -s \"$out\" ]; then printf '%s\\t%s\\n' \"$id\" \"$out\"; continue; fi; " +
            "  if command -v vipsthumbnail >/dev/null 2>&1; then " +
            "    if cliphist decode \"$id\" 2>/dev/null | vipsthumbnail stdin -s 72x72 --smartcrop centre -o \"${out}[Q=80]\" 2>/dev/null && [ -s \"$out\" ]; then " +
            "      printf '%s\\t%s\\n' \"$id\" \"$out\"; continue; " +
            "    fi; " +
            "  fi; " +
            "  fb=\"$dir/$id.img\"; " +
            "  if cliphist decode \"$id\" > \"$fb\" 2>/dev/null && [ -s \"$fb\" ]; then " +
            "    printf '%s\\t%s\\n' \"$id\" \"$fb\"; " +
            "  fi; " +
            "done",
            "--", thumbDir
        ].concat(ids);
        thumbProc.running = true;
    }

    function loadPreview(entry) {
        copyError = "";
        if (!entry) {
            previewId = "";
            previewText = "";
            previewByteLength = 0;
            previewImagePath = "";
            previewLoading = false;
            return;
        }
        if (previewId === entry.id && (entry.isImage ? previewImagePath.length > 0 : previewText.length > 0))
            return;

        previewId = entry.id;
        previewLoading = true;
        if (entry.isImage) {
            previewText = "";
            previewByteLength = 0;
            previewImagePath = "";
            const outPath = previewDir + "/" + entry.id + ".img";
            if (decodeImgProc.running)
                decodeImgProc.running = false;
            decodeImgProc.targetId = entry.id;
            decodeImgProc.targetPath = outPath;
            decodeImgProc.command = [
                "bash", "-c",
                "mkdir -p \"$1\" && cliphist decode \"$2\" > \"$3\"",
                "--", previewDir, entry.id, outPath
            ];
            decodeImgProc.running = true;
        } else {
            previewImagePath = "";
            if (decodeTextProc.running)
                decodeTextProc.running = false;
            decodeTextProc.targetId = entry.id;
            decodeTextProc.command = ["cliphist", "decode", entry.id];
            decodeTextProc.running = true;
        }
    }

    function copyEntry(entry) {
        if (!entry || busy || unverified || !available)
            return;
        copyError = "";
        copyInFlight = true;
        copyProc.command = [
            "bash", "-c",
            "set -o pipefail; cliphist decode \"$1\" | wl-copy",
            "--", entry.id
        ];
        copyProc.running = true;
    }

    function deleteEntry(entry) {
        if (!entry || busy || unverified || !available)
            return;
        clearDeleteError();
        deleteInFlight = true;
        pendingDeleteId = entry.id;
        delProc.targetId = entry.id;
        delProc.command = [
            "bash", "-c",
            "printf '%s\\n' \"$1\" | cliphist delete",
            "--", entry.raw
        ];
        delProc.running = true;
    }

    function clearAll() {
        if (busy || unverified || !available)
            return;
        clearClearError();
        clearInFlight = true;
        _clearModalPendingClose = true;
        clearProc.running = true;
    }

    Process {
        id: listProc
        command: ["cliphist", "list"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.split("\n").filter(l => l.length > 0);
                const parsed = [];
                for (let i = 0; i < Math.min(lines.length, 250); i++) {
                    const item = root.parseLine(lines[i]);
                    if (item)
                        parsed.push(item);
                }
                root.items = parsed;
                root.available = true;
                root.unverified = false;
                root.loading = false;
                root._verifyingMutation = false;
                if (root._clearModalPendingClose) {
                    root._clearModalPendingClose = false;
                    root.clearSucceeded();
                }
                root._generateThumbnails(parsed);
            }
        }
        onExited: code => {
            if (code !== 0) {
                root.loading = false;
                if (root._verifyingMutation) {
                    // Penpot 09: Mutation succeeded, but verification re-fetch failed
                    root.unverified = true;
                    root._verifyingMutation = false;
                    root._clearModalPendingClose = false;
                } else {
                    root.available = false;
                }
            }
        }
    }

    Process {
        id: thumbProc
        running: false
        stdout: SplitParser {
            onRead: line => {
                const tab = line.indexOf("\t");
                if (tab < 0)
                    return;
                const id = line.slice(0, tab).trim();
                const path = line.slice(tab + 1).trim();
                if (!id || !path)
                    return;
                const next = Object.assign({}, root.thumbMap);
                next[id] = "file://" + path;
                root.thumbMap = next;
                root.thumbRevision += 1;
            }
        }
    }

    Process {
        id: decodeTextProc
        property string targetId: ""
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (decodeTextProc.targetId !== root.previewId)
                    return;
                const txt = this.text;
                root.previewText = txt;
                root.previewByteLength = root.utf8ByteLength(txt);
                root.previewLoading = false;
            }
        }
        onExited: code => {
            if (decodeTextProc.targetId === root.previewId)
                root.previewLoading = false;
        }
    }

    Process {
        id: decodeImgProc
        property string targetId: ""
        property string targetPath: ""
        running: false
        onExited: code => {
            if (decodeImgProc.targetId !== root.previewId)
                return;
            root.previewImagePath = (code === 0) ? ("file://" + targetPath) : "";
            root.previewLoading = false;
        }
    }

    Process {
        id: copyProc
        running: false
        onExited: code => {
            root.copyInFlight = false;
            if (code === 0) {
                root.copyError = "";
                root.copySucceeded();
                ShellState.closePanels();
            } else {
                root.copyError = "Could not update the clipboard. Try again.";
            }
        }
    }

    Process {
        id: delProc
        property string targetId: ""
        running: false
        stderr: StdioCollector {
            onStreamFinished: {
                delProc.lastErr = this.text.trim();
            }
        }
        property string lastErr: ""
        onExited: code => {
            root.deleteInFlight = false;
            root.pendingDeleteId = "";
            if (code === 0) {
                root.clearDeleteError();
                if (root.previewId === delProc.targetId) {
                    root.previewId = "";
                    root.previewText = "";
                    root.previewImagePath = "";
                }
                root.refreshVerify();
            } else {
                root.deleteFailedId = delProc.targetId;
                root.deleteError = "Could not remove this item.";
                root.deleteErrorDetail = delProc.lastErr || "History storage could not be updated.";
            }
            delProc.lastErr = "";
        }
    }

    Process {
        id: clearProc
        command: ["cliphist", "wipe"]
        running: false
        stderr: StdioCollector {
            onStreamFinished: {
                clearProc.lastErr = this.text.trim();
            }
        }
        property string lastErr: ""
        onExited: code => {
            root.clearInFlight = false;
            if (code === 0) {
                root.clearClearError();
                root.previewId = "";
                root.previewText = "";
                root.previewByteLength = 0;
                root.previewImagePath = "";
                root.thumbMap = ({});
                root.thumbRevision += 1;
                root.refreshVerify();
            } else {
                root._clearModalPendingClose = false;
                root.clearError = "Could not clear history.";
                root.clearErrorDetail = clearProc.lastErr || "Allow changes, then try again.";
            }
            clearProc.lastErr = "";
        }
    }
}
