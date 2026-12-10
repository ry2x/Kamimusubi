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
    readonly property bool pickingFolder: folderPickerProc.running
    property string _reopenScreen: ""
    property bool _reopenAfterPick: false

    function refresh() {
        if (!currentProc.running)
            currentProc.running = true;
        if (!wallpaperDir || wallpaperDir.length === 0) {
            items = [];
            folderError = false;
            loading = false;
            return;
        }
        if (!scanProc.running) {
            loading = true;
            folderError = false;
            folderErrorReason = "";
            scanProc.running = true;
        }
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
            "elif command -v awww >/dev/null 2>&1; then " +
            "  awww img \"$1\" --transition-type grow --transition-fps 60 --transition-duration 0.8; " +
            "else " +
            "  echo 'Wallpaper service unavailable' >&2; exit 1; " +
            "fi",
            "--", path
        ];
        applyProc.running = true;
    }

    // Detect per-monitor wallpaper state via `awww query` (Penpot 30 State 11: mixed monitors)
    Process {
        id: currentProc
        command: ["bash", "-c",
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
                const lines = this.text.trim().split("\n").filter(l => l.length > 0);
                if (lines.length < 2)
                    return;
                if (lines[0] === "SINGLE") {
                    root.mixedMonitors = false;
                    root.monitorWallpapers = [];
                    root.currentWallpaper = lines[1].trim();
                    return;
                }
                if (lines[0] === "AWWW") {
                    const entries = [];
                    const unique = {};
                    let uniqueCount = 0;
                    let singlePath = "";
                    for (let i = 1; i < lines.length; i++) {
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

    // Scan folder & map existing WebP thumbnails (plus kick off background vipsthumbnail warm-up)
    Process {
        id: scanProc
        command: ["bash", "-c",
            "dir=\"$1\"; thumb_dir=\"$2\"; " +
            "if [ ! -d \"$dir\" ] || [ ! -r \"$dir\" ]; then echo 'ERR_DIR'; exit 2; fi; " +
            "mkdir -p \"$thumb_dir\"; " +
            "find -L \"$dir\" -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' -o -iname '*.jxl' \\) 2>/dev/null | LC_ALL=C sort | " +
            "while IFS= read -r p; do " +
            "  h=$(printf '%s' \"$p\" | sha1sum | awk '{print $1}'); " +
            "  t=\"$thumb_dir/$h.webp\"; " +
            "  if [ -f \"$t\" ] && [ \"$t\" -nt \"$p\" ]; then printf '%s\\t%s\\n' \"$p\" \"$t\"; " +
            "  else printf '%s\\t\\n' \"$p\"; fi; " +
            "done",
            "--", root.wallpaperDir, root.thumbCacheDir
        ]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = this.text.trim();
                if (raw === "ERR_DIR") {
                    root.folderError = true;
                    root.folderErrorReason = "Check folder permissions";
                    root.loading = false;
                    root.hasLoadedOnce = true;
                    return;
                }
                const prefix = root.wallpaperDir.replace(/\/+$/, "") + "/";
                const lines = raw.length > 0 ? raw.split("\n") : [];
                const list = [];
                let missingThumbs = 0;
                for (let i = 0; i < lines.length; i++) {
                    const tab = lines[i].indexOf("\t");
                    const p = tab >= 0 ? lines[i].slice(0, tab) : lines[i];
                    const t = tab >= 0 ? lines[i].slice(tab + 1) : "";
                    if (!p) continue;
                    const rel = p.startsWith(prefix) ? p.slice(prefix.length) : p;
                    const slash = rel.lastIndexOf("/");
                    const name = slash >= 0 ? rel.slice(slash + 1) : rel;
                    const folder = slash >= 0 ? rel.slice(0, slash).replace(/\//g, " / ") : root.folderLabel;
                    if (!t) missingThumbs++;
                    list.push({
                        path: p,
                        fileUrl: "file://" + p,
                        thumbUrl: t ? ("file://" + t) : ("file://" + p),
                        hasThumb: t.length > 0,
                        name: name,
                        folder: folder,
                        searchKey: (name + " " + folder).toLowerCase()
                    });
                }
                root.items = list;
                root.folderError = false;
                root.loading = false;
                root.hasLoadedOnce = true;

                if (missingThumbs > 0 && !thumbGenProc.running)
                    thumbGenProc.running = true;
            }
        }
        onExited: code => {
            if (code !== 0) {
                root.folderError = true;
                root.folderErrorReason = "Check folder permissions";
                root.loading = false;
                root.hasLoadedOnce = true;
            }
        }
    }

    // Background WebP thumbnail generator via vipsthumbnail (blazing fast, tiny disk & RAM)
    Process {
        id: thumbGenProc
        command: ["bash", "-c",
            "command -v vipsthumbnail >/dev/null 2>&1 || exit 0; " +
            "dir=\"$1\"; thumb_dir=\"$2\"; mkdir -p \"$thumb_dir\"; " +
            "find -L \"$dir\" -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' -o -iname '*.jxl' \\) 2>/dev/null | " +
            "while IFS= read -r p; do " +
            "  h=$(printf '%s' \"$p\" | sha1sum | awk '{print $1}'); " +
            "  t=\"$thumb_dir/$h.webp\"; " +
            "  if [ ! -f \"$t\" ] || [ \"$p\" -nt \"$t\" ]; then " +
            "    vipsthumbnail \"$p\" -s 520x320 --smartcrop attention -o \"$t[Q=84,strip]\" >/dev/null 2>&1 || " +
            "    vipsthumbnail \"$p\" -s 520x320 -o \"$t[Q=84,strip]\" >/dev/null 2>&1 || true; " +
            "  fi; " +
            "done",
            "--", root.wallpaperDir, root.thumbCacheDir
        ]
        running: false
        onExited: code => {
            if (code === 0) {
                root.thumbGeneration++;
                if (!scanProc.running)
                    scanProc.running = true;
            }
        }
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
