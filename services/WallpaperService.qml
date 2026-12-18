pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: root

    readonly property string wallpaperDir: Config.wallpaperDir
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

    // CLI capability detection: "unknown" | "wallpaper" | "legacy"
    property string cliMode: "unknown"
    readonly property bool wallpaperCliSupported: cliMode === "wallpaper"
    property string _mikahayahiBin: "mikahayahi"
    property bool _triedLocalCli: false
    property bool _pendingRefreshAfterProbe: false
    property bool _pendingStatusAfterProbe: false
    property string _pendingApplyAfterProbe: ""

    // Confirmed applied wallpaper across all monitors (opaque ID; "" if mixed across monitors or unset)
    property string currentWallpaper: ""
    property string currentWallpaperId: ""
    property string currentWallpaperSource: ""
    // Guaranteed still image path (never a video or project directory) for launcher/preview fallback
    property string currentPoster: ""
    property string savedWallpaperId: ""
    property string savedWallpaperSource: ""
    property string savedPoster: ""
    property bool posterFallback: false
    property bool mixedMonitors: false
    property var monitorWallpapers: [] // [{ monitor, name, path, id, kind }]

    // Normalized items:
    // [{ id, path, source, title, name, kind, projectType, kindLabel, isWorkshop, workshopId,
    //    folder, thumbnailPath, posterPath, thumbUrl, previewUrl, hasThumb, thumbFailed, thumbError, searchKey }]
    property var items: []
    property var _itemIndexById: ({})
    property bool hasLoadedOnce: false
    property bool loading: false
    property bool folderError: false
    property string folderErrorReason: ""
    property int _listGeneration: 0
    property int _statusGeneration: 0

    // On-demand prioritized thumbnail queue (new CLI path)
    property int thumbGeneration: 0
    property var _desiredThumbIds: []
    property var _thumbInFlightIds: ({})
    property var _thumbResolvedInBatch: ({})
    property var _thumbFailedIds: ({})
    property int _activeThumbBatchId: 0
    readonly property bool thumbsRunning: thumbsProc.running
    readonly property int maxThumbBatchSize: 12

    // Apply pipeline (Penpot 30 Rule 03 & 10: do not move check before success; latest selection wins)
    property bool applying: false
    property string applyingId: ""
    readonly property string applyingPath: applyingId
    property string queuedApplyId: ""
    readonly property string queuedApplyPath: queuedApplyId
    property bool applyError: false
    property string applyErrorId: ""
    readonly property string applyErrorPath: applyErrorId
    property string applyErrorReason: ""
    property string _applyStderr: ""

    signal applySucceeded(string itemId)
    signal applyFailed(string itemId, string reason)

    // Add / link / Workshop fetch, update & remove pipeline
    property bool importing: false
    property string importAction: "" // "" | "add" | "link" | "fetch" | "update" | "remove"
    property string importStatusText: ""
    property string updatingWorkshopId: ""
    property string removingWorkshopId: ""
    property bool importError: false
    property string importErrorReason: ""
    property string importWarning: ""
    property string pendingHighlightId: ""
    property string workshopQueryInput: ""
    property string workshopUserInput: ""
    property string _lastImportAction: ""
    property string _lastImportTarget: ""
    property bool _lastImportLink: false
    property string _lastImportUser: ""
    property string _importStdout: ""
    property string _importStderr: ""

    signal importSucceeded(string itemId, string action)
    signal importFailed(string action, string reason)

    property bool drawingAvailable: false
    property bool _pickingFolder: false
    property bool _pickingFile: false
    property bool _pendingFileImport: false
    readonly property bool pickingFolder: _pickingFolder || folderPickerProc.running
    readonly property bool pickingFile: _pickingFile || filePickerProc.running
    readonly property bool pickingAny: pickingFolder || pickingFile
    readonly property bool reopeningAfterPick: _reopenAfterPick
    readonly property bool hasPendingPickImport: _pendingFileImport
    property string _reopenScreen: ""
    property bool _reopenAfterPick: false

    onWallpaperDirChanged: {
        _listGeneration++;
        _desiredThumbIds = [];
        _thumbFailedIds = ({});
        _cancelThumbs();
        if (listProc.running) {
            listProc.cancelled = true;
            listProc.signal(15);
        }
    }

    function _cliEnv() {
        const env = {};
        if (root.wallpaperDir && root.wallpaperDir.length > 0)
            env["MIKAHAYAHI_WALLPAPER_DIR"] = root.wallpaperDir;
        return env;
    }

    function fileUrl(path) {
        if (!path || typeof path !== "string" || path.length === 0)
            return "";
        return "file://" + path.split("/").map(part => encodeURIComponent(part)).join("/");
    }

    function isStaticImagePath(path) {
        if (!path || typeof path !== "string" || path.length === 0)
            return false;
        if (path.startsWith("workshop:"))
            return false;
        const lower = path.toLowerCase();
        return lower.endsWith(".png")
            || lower.endsWith(".jpg")
            || lower.endsWith(".jpeg")
            || lower.endsWith(".webp")
            || lower.endsWith(".jxl");
    }

    function kindLabelFor(kind, projectType) {
        if (kind === "static")
            return "Image";
        if (kind === "video")
            return "Video";
        if (kind === "we") {
            if (projectType === "scene")
                return "WE Scene";
            if (projectType === "video")
                return "WE Video";
            return "WE Project";
        }
        return kind ? String(kind) : "Wallpaper";
    }

    function _firstErrorLine(text) {
        if (!text || typeof text !== "string")
            return "";
        const lines = text.split("\n");
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (line.length > 0) {
                return line
                    .replace(/^mikahayahi:\s*/i, "")
                    .replace(/^theme:\s*/i, "");
            }
        }
        return "";
    }

    function _basename(path) {
        if (!path || typeof path !== "string")
            return "";
        const trimmed = path.replace(/\/+$/, "");
        const idx = trimmed.lastIndexOf("/");
        return idx >= 0 ? trimmed.slice(idx + 1) : trimmed;
    }

    function _shortParent(path) {
        if (!path || typeof path !== "string")
            return "";
        const trimmed = path.replace(/\/+$/, "");
        const idx = trimmed.lastIndexOf("/");
        if (idx <= 0)
            return "";
        const parent = trimmed.slice(0, idx);
        if (Config.homeDir && parent.startsWith(Config.homeDir + "/"))
            return "~" + parent.slice(Config.homeDir.length);
        return parent;
    }

    function _savedPosterFor(id, source) {
        if (!savedPoster || savedPoster.length === 0)
            return "";
        if ((savedWallpaperId && id && savedWallpaperId === id)
            || (savedWallpaperSource && source && savedWallpaperSource === source)) {
            return savedPoster;
        }
        return "";
    }

    function _normalizeItem(raw, dirPrefix, fallbackLabel) {
        const id = raw && raw.id !== undefined && raw.id !== null ? String(raw.id) : "";
        const source = raw && raw.source ? String(raw.source) : "";
        const kind = raw && raw.kind ? String(raw.kind).toLowerCase() : "static";
        const projectType = raw && raw.projectType ? String(raw.projectType).toLowerCase() : "";
        const baseName = _basename(source || id);
        const title = (raw && raw.title && String(raw.title).trim().length > 0)
            ? String(raw.title).trim()
            : baseName;
        const isWorkshop = id.startsWith("workshop:");
        const workshopId = isWorkshop ? id.slice("workshop:".length) : "";
        const kindLabel = kindLabelFor(kind, projectType);

        let folder = "";
        if (isWorkshop) {
            folder = workshopId.length > 0 ? ("Workshop · " + workshopId) : "Workshop";
        } else if (dirPrefix && source.startsWith(dirPrefix)) {
            const rel = source.slice(dirPrefix.length);
            const slash = rel.lastIndexOf("/");
            folder = slash >= 0 ? rel.slice(0, slash).replace(/\//g, " / ") : fallbackLabel;
        } else {
            const parent = _shortParent(source);
            folder = parent.length > 0 ? parent : fallbackLabel;
        }

        const thumbPath = (raw && typeof raw.thumbnail === "string" && raw.thumbnail.length > 0)
            ? raw.thumbnail
            : "";
        let posterPath = (raw && typeof raw.poster === "string" && raw.poster.length > 0)
            ? raw.poster
            : "";
        if (kind === "static" && posterPath.length === 0 && source.length > 0)
            posterPath = source;

        const savedFallback = (kind !== "static" && posterPath.length === 0)
            ? _savedPosterFor(id, source)
            : "";
        const effectivePoster = posterPath || savedFallback;

        let thumbUrl = "";
        let previewUrl = "";
        if (kind === "static") {
            thumbUrl = thumbPath ? fileUrl(thumbPath) : fileUrl(source);
            previewUrl = posterPath ? fileUrl(posterPath) : fileUrl(source);
        } else {
            // Never pass a video file or Wallpaper Engine project directory into a Qt Image.
            thumbUrl = thumbPath
                ? fileUrl(thumbPath)
                : (effectivePoster ? fileUrl(effectivePoster) : "");
            previewUrl = effectivePoster
                ? fileUrl(effectivePoster)
                : (thumbPath ? fileUrl(thumbPath) : "");
        }

        const failedReason = _thumbFailedIds[id] || "";
        const searchParts = [
            title,
            baseName,
            folder,
            kind,
            projectType,
            kindLabel
        ];
        if (kind === "static")
            searchParts.push("image");
        if (kind === "we")
            searchParts.push("wallpaper engine");
        if (isWorkshop) {
            searchParts.push("workshop");
            searchParts.push(workshopId);
            searchParts.push(id);
        }

        return {
            id: id,
            path: id,
            source: source,
            title: title,
            name: title,
            kind: kind,
            projectType: projectType,
            kindLabel: kindLabel,
            isWorkshop: isWorkshop,
            workshopId: workshopId,
            folder: folder,
            thumbnailPath: thumbPath,
            posterPath: posterPath,
            thumbUrl: thumbUrl,
            previewUrl: previewUrl,
            hasThumb: thumbPath.length > 0,
            thumbDone: thumbPath.length > 0,
            thumbFailed: failedReason.length > 0,
            thumbError: failedReason,
            searchKey: searchParts.join(" ").toLowerCase()
        };
    }

    function _rebuildIndex(list) {
        const map = {};
        for (let i = 0; i < list.length; i++)
            map[list[i].id] = i;
        _itemIndexById = map;
    }

    function findItemById(id) {
        if (!id)
            return null;
        const idx = _itemIndexById[id];
        if (idx === undefined || idx < 0 || idx >= items.length)
            return null;
        return items[idx];
    }

    function findItemBySource(source) {
        if (!source)
            return null;
        for (let i = 0; i < items.length; i++) {
            if (items[i].source === source)
                return items[i];
        }
        return null;
    }

    function isItemApplied(item) {
        if (!item || mixedMonitors)
            return false;
        if (currentWallpaperId.length > 0 && currentWallpaperId === item.id)
            return true;
        if (currentWallpaperSource.length > 0 && currentWallpaperSource === item.source)
            return true;
        return false;
    }

    function isThumbLoading(id) {
        return !!(id && thumbsProc.running && _thumbInFlightIds[id] && !_thumbResolvedInBatch[id]);
    }

    function _reconcileStatusWithItems() {
        if (currentWallpaperSource.length > 0 && currentWallpaperId === currentWallpaperSource) {
            const match = findItemBySource(currentWallpaperSource);
            if (match) {
                currentWallpaperId = match.id;
                currentWallpaper = match.id;
            }
        }
        if (savedPoster.length > 0 && items.length > 0) {
            let changed = false;
            const next = items.slice();
            for (let i = 0; i < next.length; i++) {
                const it = next[i];
                if (it.kind !== "static" && it.posterPath.length === 0) {
                    const fallback = _savedPosterFor(it.id, it.source);
                    if (fallback.length > 0) {
                        const fallbackUrl = fileUrl(fallback);
                        const nextThumb = it.thumbnailPath ? it.thumbUrl : fallbackUrl;
                        if (it.previewUrl !== fallbackUrl || it.thumbUrl !== nextThumb) {
                            next[i] = Object.assign({}, it, {
                                previewUrl: fallbackUrl,
                                thumbUrl: nextThumb
                            });
                            changed = true;
                        }
                    }
                }
            }
            if (changed)
                items = next;
        }
    }

    function _startProbe() {
        if (cliProbeProc.running)
            return;
        _triedLocalCli = false;
        cliProbeProc._gotExit = false;
        cliProbeProc.candidate = "mikahayahi";
        cliProbeProc.command = ["mikahayahi", "wallpaper", "--help"];
        cliProbeProc.running = true;
    }

    function refresh() {
        if (!drawingProbeProc.running)
            drawingProbeProc.running = true;

        if (cliMode === "unknown") {
            _pendingRefreshAfterProbe = true;
            if (!hasLoadedOnce)
                loading = true;
            _startProbe();
            return;
        }

        refreshStatus();

        if (cliMode === "wallpaper") {
            _startWallpaperList();
            return;
        }

        // Legacy static scanner fallback
        if (scanProc.running) {
            if (!scanProc.refreshPending) {
                scanProc.refreshPending = true;
                scanProc.signal(15);
            }
            return;
        }
        startScan();
    }

    function refreshStatus() {
        if (cliMode === "unknown") {
            _pendingStatusAfterProbe = true;
            _startProbe();
            return;
        }
        if (cliMode === "wallpaper") {
            if (statusProc.running) {
                statusProc.refreshPending = true;
                statusProc.signal(15);
                return;
            }
            _startWallpaperStatus();
            return;
        }
        if (!currentProc.running)
            currentProc.running = true;
    }

    function _startWallpaperStatus() {
        statusProc.refreshPending = false;
        statusProc._gotExit = false;
        statusProc.generation = ++_statusGeneration;
        statusProc.stdoutText = "";
        statusProc.environment = _cliEnv();
        statusProc.command = [_mikahayahiBin, "wallpaper", "status", "--json"];
        statusProc.running = true;
    }

    function _startWallpaperList() {
        folderError = false;
        folderErrorReason = "";
        _thumbFailedIds = ({});
        _desiredThumbIds = [];
        _cancelThumbs();

        if (!wallpaperDir) {
            _listGeneration++;
            items = [];
            _itemIndexById = ({});
            loading = false;
            return;
        }

        _listGeneration++;
        loading = true;
        if (listProc.running) {
            listProc.restartPending = true;
            listProc.cancelled = true;
            listProc.signal(15);
            return;
        }
        _launchListProc();
    }

    function _launchListProc() {
        listProc.cancelled = false;
        listProc.restartPending = false;
        listProc._gotExit = false;
        listProc.generation = _listGeneration;
        listProc.directory = wallpaperDir;
        listProc.stdoutText = "";
        listProc.stderrText = "";
        listProc.environment = _cliEnv();
        listProc.command = [_mikahayahiBin, "wallpaper", "list", "--json"];
        listProc.running = true;
    }

    function _cancelThumbs() {
        _activeThumbBatchId++;
        _thumbInFlightIds = ({});
        _thumbResolvedInBatch = ({});
        if (thumbsProc.running) {
            thumbsProc.cancelled = true;
            thumbsProc.signal(15);
        }
    }

    function requestThumbnails(ids) {
        if (cliMode !== "wallpaper" || !Array.isArray(ids))
            return;

        const seen = {};
        const wanted = [];
        for (let i = 0; i < ids.length && wanted.length < maxThumbBatchSize; i++) {
            const id = String(ids[i] || "");
            if (!id || seen[id])
                continue;
            seen[id] = true;
            const item = findItemById(id);
            if (!item || item.hasThumb || item.thumbDone || item.thumbFailed || _thumbFailedIds[id])
                continue;
            wanted.push(id);
        }

        _desiredThumbIds = wanted;

        if (wanted.length === 0) {
            if (thumbsProc.running)
                _cancelThumbs();
            return;
        }

        if (thumbsProc.running) {
            // Cancel obsolete work if the highest-priority missing card is not in the active batch.
            const topId = wanted[0];
            if (!_thumbInFlightIds[topId] || _thumbResolvedInBatch[topId]) {
                _cancelThumbs();
            }
            return;
        }

        _startNextThumbBatch();
    }

    function retryThumbnail(id) {
        if (cliMode !== "wallpaper" || !id)
            return;
        const nextFailed = Object.assign({}, _thumbFailedIds);
        delete nextFailed[id];
        _thumbFailedIds = nextFailed;

        const idx = _itemIndexById[id];
        if (idx !== undefined && idx >= 0 && idx < items.length) {
            const next = items.slice();
            next[idx] = Object.assign({}, next[idx], {
                thumbDone: false,
                thumbFailed: false,
                thumbError: ""
            });
            items = next;
        }
        const merged = [id].concat(_desiredThumbIds.filter(other => other !== id));
        requestThumbnails(merged);
    }

    function _startNextThumbBatch() {
        if (cliMode !== "wallpaper" || thumbsProc.running)
            return;

        const batch = [];
        const inFlight = {};
        for (let i = 0; i < _desiredThumbIds.length && batch.length < maxThumbBatchSize; i++) {
            const id = _desiredThumbIds[i];
            const item = findItemById(id);
            if (!item || item.hasThumb || item.thumbDone || item.thumbFailed || _thumbFailedIds[id])
                continue;
            batch.push(id);
            inFlight[id] = true;
        }

        if (batch.length === 0) {
            _desiredThumbIds = [];
            return;
        }

        _activeThumbBatchId++;
        _thumbInFlightIds = inFlight;
        _thumbResolvedInBatch = ({});
        thumbsProc.cancelled = false;
        thumbsProc._gotExit = false;
        thumbsProc.generation = _listGeneration;
        thumbsProc.batchId = _activeThumbBatchId;
        thumbsProc.directory = wallpaperDir;
        thumbsProc.batchIds = batch;
        thumbsProc.payload = batch.map(id => JSON.stringify(id)).join("\n") + "\n";
        thumbsProc.environment = _cliEnv();
        thumbsProc.command = [_mikahayahiBin, "wallpaper", "thumbs", "--stdin", "--jsonl"];
        thumbsProc.stdinEnabled = true;
        thumbsProc.running = true;
    }

    function _applyThumbResult(entry) {
        if (!entry || typeof entry !== "object")
            return;
        const id = entry.id !== undefined && entry.id !== null ? String(entry.id) : "";
        if (!id)
            return;

        _thumbResolvedInBatch[id] = true;

        const idx = _itemIndexById[id];
        if (idx === undefined || idx < 0 || idx >= items.length)
            return;

        const prev = items[idx];
        const errMsg = (typeof entry.error === "string" && entry.error.trim().length > 0)
            ? _firstErrorLine(entry.error)
            : "";
        const thumbPath = (typeof entry.thumbnail === "string" && entry.thumbnail.length > 0)
            ? entry.thumbnail
            : prev.thumbnailPath;
        const posterPath = (typeof entry.poster === "string" && entry.poster.length > 0)
            ? entry.poster
            : prev.posterPath;

        const failed = errMsg.length > 0 || (thumbPath.length === 0 && posterPath.length === 0);
        if (failed) {
            const nextFailed = Object.assign({}, _thumbFailedIds);
            nextFailed[id] = errMsg || "Preview thumbnail unavailable";
            _thumbFailedIds = nextFailed;
        } else if (_thumbFailedIds[id]) {
            const nextFailed = Object.assign({}, _thumbFailedIds);
            delete nextFailed[id];
            _thumbFailedIds = nextFailed;
        }

        const savedFallback = (prev.kind !== "static" && posterPath.length === 0)
            ? _savedPosterFor(prev.id, prev.source)
            : "";
        const effectivePoster = posterPath || savedFallback;

        let thumbUrl = prev.thumbUrl;
        let previewUrl = prev.previewUrl;
        if (prev.kind === "static") {
            thumbUrl = thumbPath ? fileUrl(thumbPath) : fileUrl(prev.source);
            previewUrl = posterPath ? fileUrl(posterPath) : fileUrl(prev.source);
        } else {
            thumbUrl = thumbPath
                ? fileUrl(thumbPath)
                : (effectivePoster ? fileUrl(effectivePoster) : "");
            previewUrl = effectivePoster
                ? fileUrl(effectivePoster)
                : (thumbPath ? fileUrl(thumbPath) : "");
        }

        const next = items.slice();
        next[idx] = Object.assign({}, prev, {
            thumbnailPath: thumbPath,
            posterPath: posterPath,
            thumbUrl: thumbUrl,
            previewUrl: previewUrl,
            hasThumb: thumbPath.length > 0,
            thumbDone: !failed,
            thumbFailed: failed,
            thumbError: failed ? (errMsg || "Preview thumbnail unavailable") : ""
        });
        items = next;
        thumbGeneration++;
    }

    // Legacy static scanner
    function startScan() {
        folderError = false;
        folderErrorReason = "";
        if (!wallpaperDir) {
            items = [];
            _itemIndexById = ({});
            loading = false;
            return;
        }
        loading = true;
        scanProc.directory = wallpaperDir;
        scanProc.exec(["python3", Quickshell.shellPath("scripts/wallpaper-scan.py"),
                       wallpaperDir, thumbCacheDir]);
    }

    function _suspendPanelForPicker() {
        if (ShellState.isPanelOpen("wallpaper")) {
            _reopenScreen = ShellState.panelScreenName;
            _reopenAfterPick = true;
            ShellState.closePanels();
        } else {
            _reopenScreen = "";
            _reopenAfterPick = false;
        }
    }

    function chooseFolder() {
        if (Config.wallpaperDirOverride || pickingAny || _pendingFileImport)
            return;
        _suspendPanelForPicker();
        _pickingFolder = true;
        folderPickerProc._gotExit = false;
        folderPickerProc.pickedPath = "";
        folderPickerProc.running = true;
    }

    function chooseLocalFileToAdd() {
        if (!wallpaperCliSupported || pickingAny || importing || _pendingFileImport)
            return;
        _suspendPanelForPicker();
        _pickingFile = true;
        filePickerProc._gotExit = false;
        filePickerProc.pickedPath = "";
        filePickerProc.linkMode = false;
        filePickerProc.directoryMode = false;
        filePickerProc.command = [
            "zenity", "--file-selection",
            "--title=Add Wallpaper Image or Video",
            "--file-filter=Wallpapers (Images & Videos) | *.png *.jpg *.jpeg *.webp *.jxl *.mp4 *.webm *.mkv *.mov *.PNG *.JPG *.JPEG *.WEBP *.JXL *.MP4 *.WEBM *.MKV *.MOV",
            "--file-filter=All files | *"
        ];
        filePickerProc.running = true;
    }

    function chooseLocalFileToLink() {
        if (!wallpaperCliSupported || pickingAny || importing || _pendingFileImport)
            return;
        _suspendPanelForPicker();
        _pickingFile = true;
        filePickerProc._gotExit = false;
        filePickerProc.pickedPath = "";
        filePickerProc.linkMode = true;
        filePickerProc.directoryMode = false;
        filePickerProc.command = [
            "zenity", "--file-selection",
            "--title=Link Video or Wallpaper File",
            "--file-filter=Videos & Images | *.mp4 *.webm *.mkv *.mov *.png *.jpg *.jpeg *.webp *.jxl *.MP4 *.WEBM *.MKV *.MOV *.PNG *.JPG *.JPEG *.WEBP *.JXL",
            "--file-filter=All files | *"
        ];
        filePickerProc.running = true;
    }

    function chooseProjectDirToLink() {
        if (!wallpaperCliSupported || pickingAny || importing || _pendingFileImport)
            return;
        _suspendPanelForPicker();
        _pickingFile = true;
        filePickerProc._gotExit = false;
        filePickerProc.pickedPath = "";
        filePickerProc.linkMode = true;
        filePickerProc.directoryMode = true;
        filePickerProc.command = [
            "zenity", "--file-selection", "--directory",
            "--title=Link Wallpaper Engine Project Directory"
        ];
        filePickerProc.running = true;
    }

    function addLocalWallpaper(targetPath, link) {
        if (!targetPath || String(targetPath).trim().length === 0)
            return;
        if (cliMode !== "wallpaper" || importing || pickingAny || _pendingFileImport)
            return;
        const cleanPath = String(targetPath).trim();
        const useLink = !!link;
        const args = [_mikahayahiBin, "wallpaper", "add"];
        if (useLink)
            args.push("--link");
        args.push("--");
        args.push(cleanPath);
        _startImport(
            useLink ? "link" : "add",
            useLink ? "Linking wallpaper…" : "Adding wallpaper…",
            cleanPath,
            useLink,
            "",
            "",
            args
        );
    }

    function _hasEmbeddedCredentials(value) {
        return /:\/\/[^\/\s]*@/.test(value);
    }

    function fetchWorkshopItem(urlOrId, steamUser) {
        if (cliMode !== "wallpaper" || importing || pickingAny || _pendingFileImport)
            return;
        const query = urlOrId !== undefined ? String(urlOrId).trim() : workshopQueryInput.trim();
        const user = steamUser !== undefined ? String(steamUser).trim() : workshopUserInput.trim();
        workshopQueryInput = query;
        workshopUserInput = user;

        if (query.length === 0) {
            importError = true;
            importErrorReason = "Enter a Steam Workshop URL or numeric ID";
            importFailed("fetch", importErrorReason);
            return;
        }
        if (_hasEmbeddedCredentials(query)) {
            importError = true;
            importErrorReason = "Workshop URL must not contain credentials";
            importFailed("fetch", importErrorReason);
            return;
        }
        if (query.startsWith("-")) {
            importError = true;
            importErrorReason = "Invalid Workshop URL or ID";
            importFailed("fetch", importErrorReason);
            return;
        }
        if (user.length > 0 && (user.startsWith("-") || /\s/.test(user))) {
            importError = true;
            importErrorReason = "Invalid Steam username (pass a username only, without flags or spaces)";
            importFailed("fetch", importErrorReason);
            return;
        }
        const args = [_mikahayahiBin, "wallpaper", "workshop", "fetch"];
        if (user.length > 0)
            args.push("--user=" + user);
        args.push("--");
        args.push(query);
        _startImport("fetch", "Fetching from Steam Workshop…", query, false, user, "", args);
    }

    function updateWorkshopItem(idOrWorkshopId, steamUser) {
        if (cliMode !== "wallpaper" || importing || pickingAny || _pendingFileImport)
            return;
        const raw = String(idOrWorkshopId || "").trim();
        if (raw.length === 0)
            return;
        const user = steamUser !== undefined ? String(steamUser).trim() : workshopUserInput.trim();
        const workshopId = raw.startsWith("workshop:") ? raw.slice("workshop:".length) : raw;
        if (workshopId.length === 0 || workshopId.startsWith("-")) {
            importError = true;
            importErrorReason = "Invalid Workshop ID";
            importFailed("update", importErrorReason);
            return;
        }
        if (user.length > 0 && (user.startsWith("-") || /\s/.test(user))) {
            importError = true;
            importErrorReason = "Invalid Steam username (pass a username only, without flags or spaces)";
            importFailed("update", importErrorReason);
            return;
        }
        const opaqueId = raw.startsWith("workshop:") ? raw : ("workshop:" + raw);
        const args = [_mikahayahiBin, "wallpaper", "workshop", "update"];
        if (user.length > 0)
            args.push("--user=" + user);
        args.push("--");
        args.push(workshopId);
        _startImport("update", "Updating Workshop wallpaper…", workshopId, false, user, opaqueId, args);
    }

    function removeWorkshopItem(idOrWorkshopId) {
        if (cliMode !== "wallpaper" || importing || pickingAny || _pendingFileImport)
            return;
        const raw = String(idOrWorkshopId || "").trim();
        if (raw.length === 0)
            return;
        const workshopId = raw.startsWith("workshop:") ? raw.slice("workshop:".length) : raw;
        if (workshopId.length === 0 || workshopId.startsWith("-") || !/^[1-9][0-9]*$/.test(workshopId)) {
            importError = true;
            importErrorReason = "Invalid Workshop ID";
            importFailed("remove", importErrorReason);
            return;
        }
        const opaqueId = "workshop:" + workshopId;
        if (!mixedMonitors && currentWallpaperId === opaqueId) {
            importError = true;
            importErrorReason = "Switch to another wallpaper before removing this Workshop item";
            importFailed("remove", importErrorReason);
            return;
        }
        const args = [_mikahayahiBin, "wallpaper", "workshop", "remove", "--", workshopId];
        _startImport("remove", "Removing Workshop wallpaper…", workshopId, false, "", opaqueId, args);
    }

    function retryLastImport() {
        if (cliMode !== "wallpaper" || importing || pickingAny || _pendingFileImport || _lastImportAction.length === 0)
            return;
        if (_lastImportAction === "add" || _lastImportAction === "link") {
            addLocalWallpaper(_lastImportTarget, _lastImportLink);
        } else if (_lastImportAction === "fetch") {
            fetchWorkshopItem(workshopQueryInput || _lastImportTarget, workshopUserInput);
        } else if (_lastImportAction === "update") {
            updateWorkshopItem(_lastImportTarget, workshopUserInput);
        } else if (_lastImportAction === "remove") {
            removeWorkshopItem(_lastImportTarget);
        }
    }

    function clearImportFeedback() {
        importError = false;
        importErrorReason = "";
        importWarning = "";
    }

    function consumePendingHighlight() {
        const id = pendingHighlightId;
        pendingHighlightId = "";
        return id;
    }

    function _startImport(action, statusLabel, target, link, user, updatingId, args) {
        importing = true;
        importAction = action;
        importStatusText = statusLabel;
        updatingWorkshopId = action === "update" ? (updatingId || "") : "";
        removingWorkshopId = action === "remove" ? (updatingId || "") : "";
        importError = false;
        importErrorReason = "";
        importWarning = "";
        _lastImportAction = action;
        _lastImportTarget = target;
        _lastImportLink = !!link;
        _lastImportUser = user || "";
        _importStdout = "";
        _importStderr = "";
        importProc._gotExit = false;
        importProc.environment = _cliEnv();
        importProc.command = args;
        importProc.running = true;
    }

    function applyWallpaper(id) {
        if (!id)
            return;
        if (cliMode === "unknown") {
            _pendingApplyAfterProbe = id;
            _startProbe();
            return;
        }
        applyError = false;
        applyErrorId = "";
        applyErrorReason = "";

        if (applying) {
            // Penpot Rule 03: Latest selection wins
            queuedApplyId = id;
            return;
        }
        _startApply(id);
    }

    function _startApply(id) {
        applying = true;
        applyingId = id;
        queuedApplyId = "";
        _applyStderr = "";
        _statusGeneration++;
        applyProc._gotExit = false;
        applyProc.environment = _cliEnv();
        if (cliMode === "wallpaper") {
            applyProc.command = [_mikahayahiBin, "wallpaper", "set", "--", id];
        } else {
            applyProc.command = ["bash", "-c",
                "if command -v mikahayahi-theme >/dev/null 2>&1; then " +
                "  mikahayahi-theme set \"$1\"; " +
                "elif [ -x \"$HOME/.local/bin/mikahayahi-theme\" ]; then " +
                "  \"$HOME/.local/bin/mikahayahi-theme\" set \"$1\"; " +
                "elif command -v skwd-paper-v2 >/dev/null 2>&1; then " +
                "  skwd-paper-v2 apply '*' \"$1\" --transition --effect \"$2\"; " +
                "elif command -v awww >/dev/null 2>&1; then " +
                "  awww img \"$1\" --transition-type grow --transition-fps 60 --transition-duration 0.8; " +
                "else " +
                "  echo 'Wallpaper service unavailable' >&2; exit 1; " +
                "fi",
                "--", id, Config.wallpaperTransition || "random"
            ];
        }
        applyProc.running = true;
    }

    function _parseWallpaperStatusJson(rawText) {
        try {
            const data = JSON.parse(rawText);
            if (!data || typeof data !== "object")
                return;

            const saved = (data.saved && typeof data.saved === "object") ? data.saved : null;
            const sId = saved && saved.id ? String(saved.id) : "";
            const sKind = saved && saved.kind ? String(saved.kind).toLowerCase() : "static";
            const sSource = saved && saved.source ? String(saved.source) : "";
            const sPoster = saved && saved.poster ? String(saved.poster) : "";
            const fallback = !!data.fallback;

            savedWallpaperId = sId;
            savedWallpaperSource = sSource;
            savedPoster = sPoster;
            posterFallback = fallback;

            const assigns = Array.isArray(data.assignments) ? data.assignments : [];
            const entries = [];
            const unique = {};
            let uniqueCount = 0;
            let singlePath = "";
            let singleKind = "";

            for (let i = 0; i < assigns.length; i++) {
                const a = assigns[i];
                const srcPath = a && a.source && a.source.path ? String(a.source.path).trim() : "";
                const srcKind = a && a.source && a.source.kind ? String(a.source.kind).trim().toLowerCase() : "";
                if (!srcPath)
                    continue;
                const outs = Array.isArray(a.outputs) && a.outputs.length > 0 ? a.outputs : ["*"];
                const matchesSaved = !!(saved && (srcPath === sSource || (fallback && srcPath === sPoster)));
                const itemMatch = matchesSaved
                    ? (findItemById(sId) || findItemBySource(sSource))
                    : findItemBySource(srcPath);
                const resolvedId = matchesSaved
                    ? (sId || sSource)
                    : (itemMatch ? itemMatch.id : srcPath);
                const displayName = itemMatch
                    ? itemMatch.title
                    : (matchesSaved && sId.startsWith("workshop:") ? sId : _basename(srcPath));

                for (let j = 0; j < outs.length; j++) {
                    const mon = String(outs[j]).trim();
                    if (mon === Config.remoteOutputName)
                        continue;
                    entries.push({
                        monitor: mon,
                        name: displayName,
                        path: srcPath,
                        id: resolvedId,
                        kind: srcKind || (itemMatch ? itemMatch.kind : "static")
                    });
                    if (!unique[srcPath]) {
                        unique[srcPath] = true;
                        uniqueCount++;
                        singlePath = srcPath;
                        singleKind = srcKind;
                    }
                }
            }

            monitorWallpapers = entries;

            if (uniqueCount > 1) {
                mixedMonitors = true;
                currentWallpaperId = "";
                currentWallpaperSource = "";
                currentWallpaper = "";
            } else if (uniqueCount === 1) {
                mixedMonitors = false;
                if (saved && (singlePath === sSource || (fallback && singlePath === sPoster))) {
                    currentWallpaperId = sId || sSource;
                    currentWallpaperSource = sSource;
                    currentWallpaper = currentWallpaperId;
                } else {
                    const match = findItemBySource(singlePath);
                    currentWallpaperSource = singlePath;
                    currentWallpaperId = match ? match.id : singlePath;
                    currentWallpaper = currentWallpaperId;
                }
            } else if (saved && sSource.length > 0) {
                mixedMonitors = false;
                currentWallpaperId = sId || sSource;
                currentWallpaperSource = sSource;
                currentWallpaper = currentWallpaperId;
            } else {
                mixedMonitors = false;
                currentWallpaperId = "";
                currentWallpaperSource = "";
                currentWallpaper = "";
            }

            // Determine safe still poster image (never a video or project directory).
            if (sPoster.length > 0) {
                currentPoster = sPoster;
            } else if (uniqueCount === 1 && (singleKind === "" || singleKind === "static") && isStaticImagePath(singlePath)) {
                currentPoster = singlePath;
            } else {
                currentPoster = "";
            }

            _reconcileStatusWithItems();
        } catch (err) {}
    }

    // Detect `mikahayahi wallpaper` support once per service lifetime.
    Process {
        id: cliProbeProc
        property string candidate: "mikahayahi"
        property bool _gotExit: false
        running: false

        function _finish(code) {
            if (code === 0) {
                root._mikahayahiBin = candidate;
                root.cliMode = "wallpaper";
            } else if (!root._triedLocalCli && Config.homeDir && Config.homeDir.length > 0) {
                root._triedLocalCli = true;
                _gotExit = false;
                candidate = Config.homeDir + "/.local/bin/mikahayahi";
                command = [candidate, "wallpaper", "--help"];
                running = true;
                return;
            } else {
                root.cliMode = "legacy";
            }

            const wantRefresh = root._pendingRefreshAfterProbe;
            const wantStatus = root._pendingStatusAfterProbe;
            const wantApply = root._pendingApplyAfterProbe;
            root._pendingRefreshAfterProbe = false;
            root._pendingStatusAfterProbe = false;
            root._pendingApplyAfterProbe = "";

            if (wantRefresh)
                root.refresh();
            else if (wantStatus)
                root.refreshStatus();
            if (wantApply.length > 0)
                root.applyWallpaper(wantApply);
        }

        onExited: code => {
            _gotExit = true;
            _finish(code);
        }
        onRunningChanged: {
            if (!running && !_gotExit) {
                _gotExit = true;
                _finish(-1);
            }
        }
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

    // New CLI: `mikahayahi wallpaper status --json`
    Process {
        id: statusProc
        property bool refreshPending: false
        property bool _gotExit: false
        property int generation: 0
        property string stdoutText: ""
        running: false
        stdout: StdioCollector {
            onStreamFinished: statusProc.stdoutText = this.text
        }
        function _finish(code) {
            if (refreshPending) {
                refreshPending = false;
                root._startWallpaperStatus();
                return;
            }
            if (generation !== root._statusGeneration || root.applying)
                return;
            if (code === 0 && statusProc.stdoutText.trim().length > 0)
                root._parseWallpaperStatusJson(statusProc.stdoutText);
        }
        onExited: code => {
            _gotExit = true;
            _finish(code);
        }
        onRunningChanged: {
            if (!running && !_gotExit) {
                _gotExit = true;
                _finish(-1);
            }
        }
    }

    // New CLI: `mikahayahi wallpaper list --json`
    Process {
        id: listProc
        property int generation: 0
        property string directory: ""
        property bool cancelled: false
        property bool restartPending: false
        property bool _gotExit: false
        property string stdoutText: ""
        property string stderrText: ""
        running: false
        stdout: StdioCollector {
            onStreamFinished: listProc.stdoutText = this.text
        }
        stderr: StdioCollector {
            onStreamFinished: listProc.stderrText = this.text
        }
        function _finish(code) {
            if (restartPending || directory !== root.wallpaperDir || generation !== root._listGeneration) {
                const shouldRestart = restartPending && root.wallpaperDir.length > 0 && root.cliMode === "wallpaper";
                restartPending = false;
                cancelled = false;
                if (shouldRestart)
                    root._launchListProc();
                return;
            }
            if (cancelled) {
                cancelled = false;
                return;
            }
            if (code !== 0) {
                root.folderError = true;
                root.folderErrorReason = root._firstErrorLine(stderrText) || "Could not load wallpapers";
                root.loading = false;
                root.hasLoadedOnce = true;
                return;
            }
            try {
                const parsed = JSON.parse(stdoutText);
                if (!Array.isArray(parsed))
                    throw new Error("Expected JSON array");
                const prefix = directory.replace(/\/+$/, "") + "/";
                const label = root.folderLabel;
                const mapped = parsed.map(raw => root._normalizeItem(raw, prefix, label));
                root._rebuildIndex(mapped);
                root.items = mapped;
                root.folderError = false;
                root.folderErrorReason = "";
                root.loading = false;
                root.hasLoadedOnce = true;
                root._reconcileStatusWithItems();
            } catch (err) {
                root.folderError = true;
                root.folderErrorReason = "Invalid response from mikahayahi wallpaper list";
                root.loading = false;
                root.hasLoadedOnce = true;
            }
        }
        onExited: code => {
            _gotExit = true;
            _finish(code);
        }
        onRunningChanged: {
            if (!running && !_gotExit) {
                _gotExit = true;
                _finish(-1);
            }
        }
    }

    // New CLI: `mikahayahi wallpaper thumbs --stdin --jsonl`
    Process {
        id: thumbsProc
        property int generation: 0
        property int batchId: 0
        property string directory: ""
        property bool cancelled: false
        property bool _gotExit: false
        property var batchIds: []
        property string payload: ""
        running: false
        stdinEnabled: false
        onStarted: {
            if (payload.length > 0)
                thumbsProc.write(payload);
            thumbsProc.stdinEnabled = false;
        }
        stdout: SplitParser {
            onRead: line => {
                if (thumbsProc.cancelled
                    || thumbsProc.generation !== root._listGeneration
                    || thumbsProc.batchId !== root._activeThumbBatchId
                    || thumbsProc.directory !== root.wallpaperDir) {
                    return;
                }
                const trimmed = line.trim();
                if (trimmed.length === 0)
                    return;
                try {
                    const entry = JSON.parse(trimmed);
                    root._applyThumbResult(entry);
                } catch (err) {}
            }
        }
        function _finish(code) {
            const wasCancelled = cancelled;
            const stale = generation !== root._listGeneration || directory !== root.wallpaperDir;
            const sentIds = batchIds || [];
            cancelled = false;
            batchIds = [];
            payload = "";

            if (!wasCancelled && !stale) {
                // Mark any unresolved IDs in this batch as failed so we never loop endlessly.
                let failedUpdated = false;
                let nextFailed = null;
                let nextItems = null;
                for (let i = 0; i < sentIds.length; i++) {
                    const id = sentIds[i];
                    if (root._thumbResolvedInBatch[id])
                        continue;
                    if (!nextFailed)
                        nextFailed = Object.assign({}, root._thumbFailedIds);
                    nextFailed[id] = "Preview thumbnail unavailable";
                    failedUpdated = true;
                    const idx = root._itemIndexById[id];
                    if (idx !== undefined && idx >= 0 && idx < root.items.length) {
                        if (!nextItems)
                            nextItems = root.items.slice();
                        nextItems[idx] = Object.assign({}, nextItems[idx], {
                            thumbFailed: true,
                            thumbError: "Preview thumbnail unavailable"
                        });
                    }
                }
                if (failedUpdated)
                    root._thumbFailedIds = nextFailed;
                if (nextItems)
                    root.items = nextItems;
            }

            root._thumbInFlightIds = ({});
            root._thumbResolvedInBatch = ({});

            if (!stale && root._desiredThumbIds.length > 0)
                root._startNextThumbBatch();
        }
        onExited: code => {
            _gotExit = true;
            _finish(code);
        }
        onRunningChanged: {
            if (!running && !_gotExit) {
                _gotExit = true;
                _finish(-1);
            }
        }
    }

    // New CLI: `add` / `add --link` / `workshop fetch` / `workshop update`
    Process {
        id: importProc
        property bool _gotExit: false
        running: false
        stdout: StdioCollector {
            onStreamFinished: root._importStdout = this.text
        }
        stderr: StdioCollector {
            onStreamFinished: root._importStderr = this.text
        }
        function _finish(code) {
            const action = root.importAction;
            const stdoutText = root._importStdout.trim();
            const stderrText = root._importStderr.trim();
            root.importing = false;
            root.importAction = "";
            root.importStatusText = "";
            root.updatingWorkshopId = "";
            root.removingWorkshopId = "";

            if (code === 0) {
                const returnedId = stdoutText.length > 0 ? stdoutText.split("\n")[0].trim() : "";
                root.importError = false;
                root.importErrorReason = "";
                root.importWarning = stderrText.length > 0 ? root._firstErrorLine(stderrText) : "";
                if (action === "fetch")
                    root.workshopQueryInput = "";
                if (action !== "remove" && returnedId.length > 0)
                    root.pendingHighlightId = returnedId;
                root.importSucceeded(returnedId, action);
                root.refresh();
            } else {
                root.importError = true;
                root.importErrorReason = root._firstErrorLine(stderrText)
                    || (action === "fetch" ? "Could not fetch Workshop item"
                        : action === "update" ? "Could not update Workshop item"
                        : action === "remove" ? "Could not remove Workshop item"
                        : action === "link" ? "Could not link wallpaper"
                        : "Could not add wallpaper");
                root.importFailed(action, root.importErrorReason);
            }
        }
        onExited: code => {
            _gotExit = true;
            _finish(code);
        }
        onRunningChanged: {
            if (!running && !_gotExit) {
                _gotExit = true;
                _finish(-1);
            }
        }
    }

    // Legacy fallback: detect per-monitor wallpaper state via `skwd-paper-v2 status` (or `awww query`)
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
                if (root.cliMode === "wallpaper")
                    return;
                const raw = this.text.trim();
                const nl = raw.indexOf("\n");
                if (nl < 0)
                    return;
                const kind = raw.slice(0, nl).trim();
                const payload = raw.slice(nl + 1).trim();
                if (kind === "SINGLE") {
                    const p = payload.split("\n")[0].trim();
                    root.mixedMonitors = false;
                    root.monitorWallpapers = [];
                    root.currentWallpaper = p;
                    root.currentWallpaperId = p;
                    root.currentWallpaperSource = p;
                    root.currentPoster = root.isStaticImagePath(p) ? p : "";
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
                        let singleKind = "";
                        for (let i = 0; i < assigns.length; i++) {
                            const a = assigns[i];
                            const path = a && a.source && a.source.path ? String(a.source.path).trim() : "";
                            const srcKind = a && a.source && a.source.kind ? String(a.source.kind).trim().toLowerCase() : "";
                            if (!path) continue;
                            const outs = Array.isArray(a.outputs) && a.outputs.length > 0 ? a.outputs : ["*"];
                            const name = path.split("/").pop();
                            for (let j = 0; j < outs.length; j++) {
                                const mon = String(outs[j]).trim();
                                if (mon === Config.remoteOutputName) continue;
                                entries.push({ monitor: mon, name: name, path: path, id: path, kind: srcKind || "static" });
                                if (!unique[path]) {
                                    unique[path] = true;
                                    uniqueCount++;
                                    singlePath = path;
                                    singleKind = srcKind;
                                }
                            }
                        }
                        if (uniqueCount > 1) {
                            root.monitorWallpapers = entries;
                            root.mixedMonitors = true;
                            root.currentWallpaper = "";
                            root.currentWallpaperId = "";
                            root.currentWallpaperSource = "";
                            root.currentPoster = "";
                            return;
                        } else if (uniqueCount === 1) {
                            root.monitorWallpapers = entries;
                            root.mixedMonitors = false;
                            root.currentWallpaper = singlePath;
                            root.currentWallpaperId = singlePath;
                            root.currentWallpaperSource = singlePath;
                            root.currentPoster = ((singleKind === "" || singleKind === "static") && root.isStaticImagePath(singlePath))
                                ? singlePath
                                : "";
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
                        entries.push({ monitor: mon, name: name, path: path, id: path, kind: "static" });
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
                        root.currentWallpaperId = "";
                        root.currentWallpaperSource = "";
                        root.currentPoster = "";
                    } else if (uniqueCount === 1) {
                        root.mixedMonitors = false;
                        root.currentWallpaper = singlePath;
                        root.currentWallpaperId = singlePath;
                        root.currentWallpaperSource = singlePath;
                        root.currentPoster = root.isStaticImagePath(singlePath) ? singlePath : "";
                    }
                }
            }
        }
    }

    // Legacy fallback: static image scanner worker
    Process {
        id: scanProc
        property string directory
        property bool refreshPending: false

        stdout: SplitParser {
            onRead: line => {
                if (root.cliMode === "wallpaper" || scanProc.refreshPending || scanProc.directory !== root.wallpaperDir)
                    return;
                const prefix = scanProc.directory.replace(/\/+$/, "") + "/";
                const rows = JSON.parse(line);
                const mapped = rows.map(([path, thumb]) => {
                    const rel = path.startsWith(prefix) ? path.slice(prefix.length) : path;
                    const slash = rel.lastIndexOf("/");
                    const name = rel.slice(slash + 1);
                    const folder = slash >= 0 ? rel.slice(0, slash).replace(/\//g, " / ") : root.folderLabel;
                    const url = root.fileUrl(path);
                    return {
                        id: path,
                        path: path,
                        source: path,
                        title: name,
                        name: name,
                        kind: "static",
                        projectType: "",
                        kindLabel: "Image",
                        isWorkshop: false,
                        workshopId: "",
                        folder: folder,
                        thumbnailPath: thumb || "",
                        posterPath: path,
                        fileUrl: url,
                        thumbUrl: thumb ? root.fileUrl(thumb) : url,
                        previewUrl: url,
                        hasThumb: !!thumb,
                        thumbFailed: false,
                        thumbError: "",
                        searchKey: (name + " " + folder + " static image").toLowerCase()
                    };
                });
                root._rebuildIndex(mapped);
                root.items = mapped;
                if (!root.loading)
                    root.thumbGeneration++;
                root.loading = false;
                root.hasLoadedOnce = true;
            }
        }
        onExited: code => {
            if (root.cliMode === "wallpaper")
                return;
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
        property bool _gotExit: false
        property string pickedPath: ""
        command: ["zenity", "--file-selection", "--directory", "--title=Select Wallpaper Folder", "--filename=" + root.wallpaperDir + "/"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: folderPickerProc.pickedPath = this.text.trim()
        }
        function _finish(code) {
            root._pickingFolder = false;
            const chosen = pickedPath;
            pickedPath = "";
            if (code === 0 && chosen.length > 0)
                Config.saveWallpaperSettings({ directory: chosen });
            if (root._reopenAfterPick)
                reopenTimer.restart();
        }
        onExited: code => {
            _gotExit = true;
            _finish(code);
        }
        onRunningChanged: {
            if (!running && !_gotExit) {
                _gotExit = true;
                _finish(-1);
            }
        }
    }

    Process {
        id: filePickerProc
        property bool _gotExit: false
        property bool linkMode: false
        property bool directoryMode: false
        property string pickedPath: ""
        running: false
        stdout: StdioCollector {
            onStreamFinished: filePickerProc.pickedPath = this.text.trim()
        }
        function _finish(code) {
            root._pickingFile = false;
            const chosen = pickedPath;
            const useLink = linkMode;
            pickedPath = "";
            if (code === 0 && chosen.length > 0) {
                root._pendingFileImport = true;
                Qt.callLater(() => {
                    if (!root._pendingFileImport)
                        return;
                    root._pendingFileImport = false;
                    root.addLocalWallpaper(chosen, useLink);
                });
            }
            if (root._reopenAfterPick)
                reopenTimer.restart();
        }
        onExited: code => {
            _gotExit = true;
            _finish(code);
        }
        onRunningChanged: {
            if (!running && !_gotExit) {
                _gotExit = true;
                _finish(-1);
            }
        }
    }

    Process {
        id: applyProc
        property bool _gotExit: false
        running: false
        stderr: StdioCollector {
            onStreamFinished: root._applyStderr = this.text || ""
        }
        function _finish(code) {
            const finishedId = root.applyingId;
            const errText = root._firstErrorLine(root._applyStderr);
            const hasNext = root.queuedApplyId.length > 0;

            if (code === 0) {
                const matched = root.findItemById(finishedId);
                root.currentWallpaperId = finishedId;
                root.currentWallpaper = finishedId;
                root.currentWallpaperSource = matched ? matched.source : finishedId;
                if (matched) {
                    if (matched.kind === "static")
                        root.currentPoster = matched.source;
                    else
                        root.currentPoster = matched.posterPath || "";
                } else if (root.isStaticImagePath(finishedId)) {
                    root.currentPoster = finishedId;
                } else {
                    root.currentPoster = "";
                }
                root.mixedMonitors = false;
                root.posterFallback = false;
                root.applyError = false;
                root.applyErrorId = "";
                root.applyErrorReason = "";
                Theme.reload();
                root.applySucceeded(finishedId);
            } else {
                root.applyError = true;
                root.applyErrorId = finishedId;
                root.applyErrorReason = errText || "Check the wallpaper service";
                root.applyFailed(finishedId, root.applyErrorReason);
            }

            if (hasNext) {
                const next = root.queuedApplyId;
                root.queuedApplyId = "";
                root._startApply(next);
            } else {
                root.applying = false;
                root.applyingId = "";
                if (code === 0 && root.cliMode === "wallpaper")
                    root.refreshStatus();
            }
        }
        onExited: code => {
            _gotExit = true;
            _finish(code);
        }
        onRunningChanged: {
            if (!running && !_gotExit) {
                _gotExit = true;
                _finish(-1);
            }
        }
    }
}
