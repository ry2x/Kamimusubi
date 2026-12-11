pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: root

    property string wallpaperDir: Config.wallpaperDir
    readonly property string thumbCacheDir: {
        const cacheHome = Quickshell.env("XDG_CACHE_HOME");
        const base = cacheHome && cacheHome.length > 0 ? cacheHome : (Config.homeDir + "/.cache");
        return base + "/kamimusubi/wallpapers/thumbs-520";
    }
    readonly property string folderLabel: {
        if (!wallpaperDir || wallpaperDir.length === 0)
            return "Not set";
        const trimmed = wallpaperDir.replace(/\/+$/, "");
        const idx = trimmed.lastIndexOf("/");
        return idx >= 0 ? trimmed.slice(idx + 1) : trimmed;
    }

    // Confirmed applied wallpaper across all monitors ("" if mixed across monitors or unset)
    property string currentWallpaper: ""
    property bool mixedMonitors: false
    property var monitorWallpapers: [] // [{ monitor, name, path }]

    // Items: [{ path, fileUrl, thumbUrl, name, folder, searchKey }]
    property var items: []
    property bool hasLoadedOnce: false
    property bool loading: false
    property bool folderError: false
    property string folderErrorReason: ""

    // Apply pipeline (Penpot 30 Rule 03 & 10: do not move check before success; latest selection wins)
    property bool applying: false
    property string applyingPath: ""
    property string queuedApplyPath: ""
    property bool applyError: false
    property string applyErrorPath: ""
    property string applyErrorReason: ""
    property int thumbGeneration: 0
    property bool drawingAvailable: false
    readonly property bool pickingFolder: folderPickerProc.running
    property string _reopenScreen: ""
    property bool _reopenAfterPick: false

    function refresh() {
        if (!drawingProbeProc.running)
            drawingProbeProc.running = true;
        if (!currentProc.running)
            currentProc.running = true;
        if (scanProc.running) {
            if (!scanProc.refreshPending) {
                scanProc.refreshPending = true;
                scanProc.signal(15);
            }
            return;
        }
        startScan();
    }

    function startScan() {
        folderError = false;
        folderErrorReason = "";
        if (!wallpaperDir) {
            items = [];
            loading = false;
            return;
        }
        loading = true;
        scanProc.directory = wallpaperDir;
        scanProc.exec(["python3", Quickshell.shellPath("scripts/wallpaper-scan.py"),
                       wallpaperDir, thumbCacheDir]);
    }

    function chooseFolder() {
        if (folderPickerProc.running)
            return;
        if (ShellState.isPanelOpen("wallpaper")) {
            _reopenScreen = ShellState.panelScreenName;
            _reopenAfterPick = true;
            ShellState.closePanels();
        } else {
            _reopenScreen = "";
            _reopenAfterPick = false;
        }
        folderPickerProc.running = true;
    }

    function applyWallpaper(path) {
        if (!path)
            return;
        applyError = false;
        applyErrorPath = "";
        applyErrorReason = "";

        if (applying) {
            // Penpot Rule 03: Latest selection wins
            queuedApplyPath = path;
            return;
        }
        _startApply(path);
    }

    function _startApply(path) {
        applying = true;
        applyingPath = path;
        queuedApplyPath = "";
        applyProc.command = ["bash", "-c",
            "if command -v mikahayahi-theme >/dev/null 2>&1; then " +
            "  mikahayahi-theme set \"$1\"; " +
            "elif [ -x \"$HOME/Profile/Mikahayahi/base/.local/bin/mikahayahi-theme\" ]; then " +
            "  \"$HOME/Profile/Mikahayahi/base/.local/bin/mikahayahi-theme\" set \"$1\"; " +
            "elif command -v skwd-paper-v2 >/dev/null 2>&1; then " +
            "  skwd-paper-v2 apply '*' \"$1\" --transition --effect \"$2\"; " +
            "elif command -v awww >/dev/null 2>&1; then " +
            "  awww img \"$1\" --transition-type grow --transition-fps 60 --transition-duration 0.8; " +
            "else " +
            "  echo 'Wallpaper service unavailable' >&2; exit 1; " +
            "fi",
            "--", path, Config.wallpaperTransition || "random"
        ];
        applyProc.running = true;
    }

    // Opt-in Drawing transition probe (requires skwd-deck-bin + skwd-drawing-model)
    Process {
        id: drawingProbeProc
        command: ["bash", "-c",
            "pack=\"${SKWD_DRAWING_HOME:-/usr/share/skwd-deck/models/drawing}/pack.json\"; " +
            "command -v skwd-wall-draw >/dev/null 2>&1 && [ -r \"$pack\" ] && echo yes || echo no"
        ]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.drawingAvailable = (this.text.trim() === "yes")
        }
    }

    // Detect per-monitor wallpaper state via `skwd-paper-v2 status` (or `awww query` fallback)
    Process {
        id: currentProc
        command: ["bash", "-c",
            "if command -v skwd-paper-v2 >/dev/null 2>&1; then " +
            "  out=$(skwd-paper-v2 status 2>/dev/null || true); " +
            "  if [ -n \"$out\" ] && printf '%s' \"$out\" | grep -q '\"assignments\"'; then " +
            "    printf 'SKWD\\n%s\\n' \"$out\"; exit 0; " +
            "  fi; " +
            "fi; " +
            "if command -v awww >/dev/null 2>&1; then " +
            "  out=$(awww query 2>/dev/null || true); " +
            "  if [ -n \"$out\" ]; then printf 'AWWW\\n%s\\n' \"$out\"; exit 0; fi; " +
            "fi; " +
            "for f in \"$HOME/.local/state/mikahayahi/theme/current-wallpaper\" \"$HOME/.local/state/rystal-shell/theme/current-wallpaper\"; do " +
            "  if [ -s \"$f\" ]; then printf 'SINGLE\\n'; cat \"$f\"; exit 0; fi; " +
            "done; " +
            "[ -L \"$HOME/.local/share/bg\" ] && { printf 'SINGLE\\n'; readlink -f -- \"$HOME/.local/share/bg\"; } || true"
        ]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = this.text.trim();
                const nl = raw.indexOf("\n");
                if (nl < 0)
                    return;
                const kind = raw.slice(0, nl).trim();
                const payload = raw.slice(nl + 1).trim();
                if (kind === "SINGLE") {
                    root.mixedMonitors = false;
                    root.monitorWallpapers = [];
                    root.currentWallpaper = payload.split("\n")[0].trim();
                    return;
                }
                if (kind === "SKWD") {
                    try {
                        const data = JSON.parse(payload);
                        const assigns = (data && data.result && Array.isArray(data.result.assignments))
                            ? data.result.assignments
                            : [];
                        const entries = [];
                        const unique = {};
                        let uniqueCount = 0;
                        let singlePath = "";
                        for (let i = 0; i < assigns.length; i++) {
                            const a = assigns[i];
                            const path = a && a.source && a.source.path ? String(a.source.path).trim() : "";
                            if (!path) continue;
                            const outs = Array.isArray(a.outputs) && a.outputs.length > 0 ? a.outputs : ["*"];
                            const name = path.split("/").pop();
                            for (let j = 0; j < outs.length; j++) {
                                const mon = String(outs[j]).trim();
                                if (mon === Config.remoteOutputName) continue;
                                entries.push({ monitor: mon, name: name, path: path });
                                if (!unique[path]) {
                                    unique[path] = true;
                                    uniqueCount++;
                                    singlePath = path;
                                }
                            }
                        }
                        if (uniqueCount > 1) {
                            root.monitorWallpapers = entries;
                            root.mixedMonitors = true;
                            root.currentWallpaper = "";
                            return;
                        } else if (uniqueCount === 1) {
                            root.monitorWallpapers = entries;
                            root.mixedMonitors = false;
                            root.currentWallpaper = singlePath;
                            return;
                        }
                    } catch (e) {}
                    return;
                }
                const lines = payload.split("\n").filter(l => l.length > 0);
                if (kind === "AWWW") {
                    const entries = [];
                    const unique = {};
                    let uniqueCount = 0;
                    let singlePath = "";
                    for (let i = 0; i < lines.length; i++) {
                        // Format: ": DP-1: 2560x1440, scale: 1, currently displaying: image: /path/to/img"
                        const m = lines[i].match(/^\s*:?\s*([^:\s]+):.*currently displaying:\s*image:\s*(.+)$/);
                        if (!m) continue;
                        const mon = m[1].trim();
                        const path = m[2].trim();
                        if (mon === Config.remoteOutputName) continue;
                        const name = path.split("/").pop();
                        entries.push({ monitor: mon, name: name, path: path });
                        if (!unique[path]) {
                            unique[path] = true;
                            uniqueCount++;
                            singlePath = path;
                        }
                    }
                    root.monitorWallpapers = entries;
                    if (uniqueCount > 1) {
                        root.mixedMonitors = true;
                        root.currentWallpaper = "";
                    } else if (uniqueCount === 1) {
                        root.mixedMonitors = false;
                        root.currentWallpaper = singlePath;
                    }
                }
            }
        }
    }

    // The worker emits the initial list before doing any image conversion.
    // A second snapshot is emitted only when it has published new thumbnails.
    Process {
        id: scanProc
        property string directory
        property bool refreshPending: false

        stdout: SplitParser {
            onRead: line => {
                if (scanProc.refreshPending || scanProc.directory !== root.wallpaperDir)
                    return;
                const prefix = scanProc.directory.replace(/\/+$/, "") + "/";
                const rows = JSON.parse(line);
                root.items = rows.map(([path, thumb]) => {
                    const rel = path.startsWith(prefix) ? path.slice(prefix.length) : path;
                    const slash = rel.lastIndexOf("/");
                    const name = rel.slice(slash + 1);
                    const folder = slash >= 0 ? rel.slice(0, slash).replace(/\//g, " / ") : root.folderLabel;
                    const fileUrl = root.fileUrl(path);
                    return {
                        path: path,
                        fileUrl: fileUrl,
                        thumbUrl: thumb ? root.fileUrl(thumb) : fileUrl,
                        hasThumb: !!thumb,
                        name: name,
                        folder: folder,
                        searchKey: (name + " " + folder).toLowerCase()
                    };
                });
                if (!root.loading)
                    root.thumbGeneration++;
                root.loading = false;
                root.hasLoadedOnce = true;
            }
        }
        onExited: code => {
            if (refreshPending || directory !== root.wallpaperDir) {
                refreshPending = false;
                root.startScan();
            } else if (code !== 0 && root.loading) {
                root.folderError = true;
                root.folderErrorReason = "Check folder permissions";
                root.loading = false;
                root.hasLoadedOnce = true;
            }
        }
    }

    function fileUrl(path) {
        return "file://" + path.split("/").map(part => encodeURIComponent(part)).join("/");
    }

    Timer {
        id: reopenTimer
        interval: 60
        repeat: false
        onTriggered: {
            if (root._reopenAfterPick) {
                const screen = root._reopenScreen;
                root._reopenAfterPick = false;
                root._reopenScreen = "";
                if (!ShellState.isPanelOpen("wallpaper"))
                    ShellState.togglePanel("wallpaper", screen);
            }
        }
    }

    Process {
        id: folderPickerProc
        command: ["zenity", "--file-selection", "--directory", "--title=Select Wallpaper Folder", "--filename=" + root.wallpaperDir + "/"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const chosen = this.text.trim();
                if (chosen.length > 0) {
                    root.wallpaperDir = chosen;
                    Config.saveWallpaperSettings({ directory: chosen });
                    root.hasLoadedOnce = false;
                    root.refresh();
                }
            }
        }
        onExited: {
            if (root._reopenAfterPick)
                reopenTimer.restart();
        }
    }

    Process {
        id: applyProc
        running: false
        stderr: StdioCollector {
            onStreamFinished: {
                if (this.text && this.text.trim().length > 0)
                    root.applyErrorReason = this.text.trim().split("\n")[0];
            }
        }
        onExited: code => {
            const finishedPath = root.applyingPath;
            root.applying = false;
            root.applyingPath = "";

            if (code === 0) {
                root.currentWallpaper = finishedPath;
                root.mixedMonitors = false;
                root.applyError = false;
                root.applyErrorPath = "";
                root.applyErrorReason = "";
                Theme.reload();
            } else {
                root.applyError = true;
                root.applyErrorPath = finishedPath;
                if (!root.applyErrorReason)
                    root.applyErrorReason = "Check the wallpaper service";
            }

            if (root.queuedApplyPath.length > 0) {
                const next = root.queuedApplyPath;
                root.queuedApplyPath = "";
                root._startApply(next);
            }
        }
    }
}
