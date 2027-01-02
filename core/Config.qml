pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Layout geometry (Penpot 02 / Statusbar & Tray)
    readonly property int barWidth: 44
    readonly property int barInnerWidth: 36
    readonly property int barPadding: 4
    readonly property int barOuterMargin: 8
    readonly property int barRadius: 16

    // 3-tier height density thresholds (Penpot 34 / Height and density rules)
    readonly property int regularHeightThreshold: 840
    readonly property int minimalHeightThreshold: 560

    // Hover tooltip delay (Penpot 31 / 33)
    readonly property int tooltipDelayMs: 350

    // Paths
    readonly property string homeDir: Quickshell.env("HOME") || ""
    readonly property string loadedShellDir: Quickshell.shellPath("").replace(/\/+$/, "")
    readonly property string shellDir: Quickshell.env("KAMIMUSUBI_DIR") || loadedShellDir
    readonly property string configDir: {
        const cfgHome = Quickshell.env("XDG_CONFIG_HOME");
        const base = cfgHome && cfgHome.length > 0 ? cfgHome : (homeDir + "/.config");
        return base + "/kamimusubi";
    }
    readonly property string configPath: Quickshell.env("KAMIMUSUBI_CONFIG") || (configDir + "/config.json")
    readonly property string cacheDir: {
        const cacheHome = Quickshell.env("XDG_CACHE_HOME");
        const base = cacheHome && cacheHome.length > 0 ? cacheHome : (homeDir + "/.cache");
        return base + "/kamimusubi";
    }
    readonly property string stateDir: {
        const stateHome = Quickshell.env("XDG_STATE_HOME");
        const base = stateHome && stateHome.length > 0 ? stateHome : (homeDir + "/.local/state");
        return base + "/kamimusubi";
    }
    readonly property string runtimeDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/kamimusubi"
    readonly property string themePath: cacheDir + "/theme.json"
    readonly property string launcherBgPath: cacheDir + "/launcher_bg.png"
    readonly property string appHistoryPath: stateDir + "/app-history.json"
    readonly property string emojiRecentPath: stateDir + "/emoji-recent.json"
    readonly property string caffeineStatePath: runtimeDir + "/caffeine-mode"
    readonly property string wallpaperTransitionStatePath: runtimeDir + "/wallpaper-transition.json"
    readonly property string notificationCountStatePath: runtimeDir + "/notifications-count"
    readonly property string weatherLockStatePath: runtimeDir + "/weather-lock.json"
    readonly property string lockStatePath: runtimeDir + "/lock.state"
    readonly property string cli: Quickshell.env("KAMIMUSUBI_CLI") || "kamimusubi"

    // Telemetry & weather intervals
    readonly property int metricsIntervalMs: 2500
    readonly property int weatherIntervalMs: 30 * 60 * 1000
    readonly property int weatherStaleMs: 45 * 60 * 1000

    // External commands
    readonly property string themeSwitcherCmd: "mikahayahi-theme"

    // ============================================================
    // User-configurable settings (~/.config/kamimusubi/config.json)
    // Ported & extended from Rystal-shell config.json schema
    // ============================================================
    readonly property var defaultWorldClocks: [
        {
            label: "London",
            tz: "Europe/London"
        },
        {
            label: "Brisbane",
            tz: "Australia/Brisbane"
        },
        {
            label: "New York",
            tz: "America/New_York"
        },
        {
            label: "Los Angeles",
            tz: "America/Los_Angeles"
        }
    ]

    property string brightnessBackend: _defaults.brightnessBackend // "auto" | "ddcutil" | "brightnessctl"
    property var batteryShow: _defaults.batteryShow          // "auto" | true | false
    property string weatherLocation: _defaults.weatherLocation
    readonly property string weatherLocationKey: Qt.md5(weatherLocation)
    property int notificationsMaxCount: _defaults.notificationsMaxCount
    property bool notificationsShowBanners: _defaults.notificationsShowBanners
    property bool notificationsPlaySounds: _defaults.notificationsPlaySounds
    property bool notificationsAllowCriticalInDnd: _defaults.notificationsAllowCriticalInDnd
    property var notificationsMutedApps: _defaults.notificationsMutedApps

    property string appAudioControl: _defaults.appAudioControl
    property string appBluetoothSettings: _defaults.appBluetoothSettings
    property string appWifiSettings: _defaults.appWifiSettings
    property string appUpdateManager: _defaults.appUpdateManager
    property string appSystemMonitor: _defaults.appSystemMonitor
    property string appConfigEditor: _defaults.appConfigEditor
    property string appGtkSettings: _defaults.appGtkSettings
    property string appQtSettings: _defaults.appQtSettings

    property var worldClocks: _defaults.worldClocks

    property string recorderSavePath: _defaults.recorderSavePath
    property string recorderFilenameFormat: _defaults.recorderFilenameFormat
    property bool recorderRecordAudio: _defaults.recorderRecordAudio
    property string recorderAudioSource: _defaults.recorderAudioSource // "system" | "mic"

    property string profileAvatarPath: _defaults.profileAvatarPath
    property string profileHandle: _defaults.profileHandle
    property string profileOs: _defaults.profileOs

    readonly property string wallpaperDirOverride: expandPath(Quickshell.env("MIKAHAYAHI_WALLPAPER_DIR"))
    property string wallpaperDir: _defaults.wallpaperDir
    property bool wallpaperAutoRandom: _defaults.wallpaperAutoRandom
    property int wallpaperIntervalMinutes: _defaults.wallpaperIntervalMinutes
    property string _configWallpaperTransition: _defaults._configWallpaperTransition
    property int _configWallpaperTransitionDurationMs: _defaults._configWallpaperTransitionDurationMs
    property string _sessionWallpaperTransition: ""
    property int _sessionWallpaperTransitionDurationMs: -1
    readonly property string wallpaperTransition: _sessionWallpaperTransition.length > 0 ? _sessionWallpaperTransition : _configWallpaperTransition
    readonly property int wallpaperTransitionDurationMs: _sessionWallpaperTransitionDurationMs >= 0 ? _sessionWallpaperTransitionDurationMs : _configWallpaperTransitionDurationMs
    property bool lockLiveWallpaper: _defaults.lockLiveWallpaper
    property int lockLiveWallpaperIdleSeconds: _defaults.lockLiveWallpaperIdleSeconds
    property string lockQuoteIcon: _defaults.lockQuoteIcon
    property string lockQuoteTitle: _defaults.lockQuoteTitle
    property string lockQuoteSubtitle: _defaults.lockQuoteSubtitle
    property string remoteOutputName: _defaults.remoteOutputName

    property int configRevision: 0
    property bool initialLoadFinished: false
    onLoadFinished: initialLoadFinished = true

    function expandPath(raw) {
        if (!raw || typeof raw !== "string")
            return "";
        const s = raw.trim();
        if (s === "~")
            return homeDir;
        if (s.startsWith("~/"))
            return homeDir + s.slice(1);
        return s;
    }

    function appCommand(argv) {
        return [cli, "__launch", "--", ...argv];
    }

    function launchApp(argv, workingDirectory = "") {
        Quickshell.execDetached({
            command: appCommand(argv),
            workingDirectory: workingDirectory
        });
    }

    function launchDesktopEntry(entry) {
        // GTK handles desktop file field codes, Path and D-Bus activation.
        // Its terminal lookup can miss Kitty on a Mikahayahi installation.
        if (entry.runInTerminal && entry.command.length > 0) {
            launchApp([Quickshell.env("TERMINAL") || "kitty", "-e", ...entry.command], entry.workingDirectory);
        } else {
            launchApp(["gtk-launch", "--", entry.id]);
        }
    }

    function launchCommand(cmdStr) {
        if (!cmdStr || typeof cmdStr !== "string" || cmdStr.trim().length === 0)
            return;
        launchApp(["bash", "-c", "exec " + cmdStr.trim()]);
    }

    readonly property var _defaults: ({
            brightnessBackend: "auto",
            batteryShow: "auto",
            weatherLocation: Quickshell.env("KAMIMUSUBI_WEATHER_LOCATION") || "",
            notificationsMaxCount: 30,
            notificationsShowBanners: true,
            notificationsPlaySounds: true,
            notificationsAllowCriticalInDnd: false,
            notificationsMutedApps: [],
            appAudioControl: "pavucontrol",
            appBluetoothSettings: "blueman-manager",
            appWifiSettings: "nm-connection-editor",
            appUpdateManager: "kitty --title PacUpdate par_tui",
            appSystemMonitor: "missioncenter",
            appConfigEditor: "kitty -e nvim",
            appGtkSettings: "nwg-look",
            appQtSettings: "qt6ct",
            worldClocks: defaultWorldClocks,
            recorderSavePath: homeDir + "/Videos/recordings",
            recorderFilenameFormat: "recording_%Y-%m-%d_%H.%M.%S.mp4",
            recorderRecordAudio: true,
            recorderAudioSource: "system",
            profileAvatarPath: homeDir + "/.face",
            profileHandle: "",
            profileOs: "",
            wallpaperDir: wallpaperDirOverride || (homeDir + "/Pictures/Wallpapers"),
            wallpaperAutoRandom: false,
            wallpaperIntervalMinutes: 60,
            _configWallpaperTransition: "random",
            _configWallpaperTransitionDurationMs: 0,
            lockLiveWallpaper: true,
            lockLiveWallpaperIdleSeconds: 30,
            lockQuoteIcon: "\u{F0674}",
            lockQuoteTitle: "The Only Neat Thing To Do",
            lockQuoteSubtitle: "The Starry Rift",
            remoteOutputName: "RMT-1"
        })

    signal loadFinished(bool success)

    function applyConfigJson(raw) {
        try {
            const data = JSON.parse(raw);
            if (!data || typeof data !== "object" || Array.isArray(data))
                throw new Error("Expected a JSON object");

            // A watcher may see an earlier write before the next one has finished.
            _mergeSections(data, _writing);
            _mergeSections(data, _pendingPatches);

            // Build the full snapshot first. A failed read must not reset live bindings.
            const next = Object.assign({}, _defaults);
            // brightness
            if (data.brightness && typeof data.brightness === "object") {
                const b = data.brightness.backend;
                if (b === "auto" || b === "ddcutil" || b === "brightnessctl")
                    next.brightnessBackend = b;
            }

            // battery
            if (data.battery && typeof data.battery === "object") {
                const s = data.battery.show;
                if (s === "auto" || s === true || s === false)
                    next.batteryShow = s;
            }

            // weather
            if (data.weather && typeof data.weather === "object" && typeof data.weather.location === "string") {
                next.weatherLocation = next.weatherLocation || data.weather.location.trim();
            }

            // notifications
            if (data.notifications && typeof data.notifications === "object") {
                const nf = data.notifications;
                const n = Number(nf.maxCount);
                if (isFinite(n) && n >= 1)
                    next.notificationsMaxCount = Math.max(1, Math.min(200, Math.round(n)));
                if (typeof nf.showBanners === "boolean")
                    next.notificationsShowBanners = nf.showBanners;
                if (typeof nf.playSounds === "boolean")
                    next.notificationsPlaySounds = nf.playSounds;
                if (typeof nf.allowCriticalInDnd === "boolean")
                    next.notificationsAllowCriticalInDnd = nf.allowCriticalInDnd;
                if (Array.isArray(nf.mutedApps)) {
                    const mlist = [];
                    const seen = {};
                    for (let i = 0; i < nf.mutedApps.length; i++) {
                        const a = typeof nf.mutedApps[i] === "string" ? nf.mutedApps[i].trim() : "";
                        if (a && !seen[a]) {
                            seen[a] = true;
                            mlist.push(a);
                        }
                    }
                    next.notificationsMutedApps = mlist;
                }
            }

            // externalApps
            if (data.externalApps && typeof data.externalApps === "object") {
                const ea = data.externalApps;
                if (typeof ea.audioControl === "string" && ea.audioControl.trim().length > 0)
                    next.appAudioControl = ea.audioControl.trim();
                if (typeof ea.bluetoothSettings === "string" && ea.bluetoothSettings.trim().length > 0)
                    next.appBluetoothSettings = ea.bluetoothSettings.trim();
                if (typeof ea.wifiSettings === "string" && ea.wifiSettings.trim().length > 0)
                    next.appWifiSettings = ea.wifiSettings.trim();
                if (typeof ea.updateManager === "string" && ea.updateManager.trim().length > 0)
                    next.appUpdateManager = ea.updateManager.trim();
                if (typeof ea.systemMonitor === "string" && ea.systemMonitor.trim().length > 0)
                    next.appSystemMonitor = ea.systemMonitor.trim();
                if (typeof ea.configEditor === "string" && ea.configEditor.trim().length > 0)
                    next.appConfigEditor = ea.configEditor.trim();
                if (typeof ea.gtkSettings === "string" && ea.gtkSettings.trim().length > 0)
                    next.appGtkSettings = ea.gtkSettings.trim();
                if (typeof ea.qtSettings === "string" && ea.qtSettings.trim().length > 0)
                    next.appQtSettings = ea.qtSettings.trim();
            }

            // worldClocks
            if (Array.isArray(data.worldClocks)) {
                const parsedClocks = [];
                for (let i = 0; i < data.worldClocks.length && parsedClocks.length < 8; i++) {
                    const entry = data.worldClocks[i];
                    if (entry && typeof entry.label === "string" && typeof entry.tz === "string" && entry.label.trim().length > 0 && entry.tz.trim().length > 0) {
                        parsedClocks.push({
                            label: entry.label.trim(),
                            tz: entry.tz.trim()
                        });
                    }
                }
                if (parsedClocks.length > 0)
                    next.worldClocks = parsedClocks;
            }

            // recorder
            if (data.recorder && typeof data.recorder === "object") {
                const rec = data.recorder;
                if (typeof rec.savePath === "string" && rec.savePath.trim().length > 0)
                    next.recorderSavePath = expandPath(rec.savePath);
                if (typeof rec.filenameFormat === "string" && rec.filenameFormat.trim().length > 0)
                    next.recorderFilenameFormat = rec.filenameFormat.trim();
                if (typeof rec.recordAudio === "boolean")
                    next.recorderRecordAudio = rec.recordAudio;
                if (rec.audioSource === "system" || rec.audioSource === "mic")
                    next.recorderAudioSource = rec.audioSource;
            }

            // profile
            if (data.profile && typeof data.profile === "object") {
                const pr = data.profile;
                if (typeof pr.avatarPath === "string")
                    next.profileAvatarPath = expandPath(pr.avatarPath);
                if (typeof pr.handle === "string")
                    next.profileHandle = pr.handle.trim();
                if (typeof pr.os === "string")
                    next.profileOs = pr.os.trim();
            }

            // wallpaper
            if (data.wallpaper && typeof data.wallpaper === "object") {
                const wp = data.wallpaper;
                if (!wallpaperDirOverride && typeof wp.directory === "string" && wp.directory.trim().length > 0)
                    next.wallpaperDir = expandPath(wp.directory);
                if (typeof wp.autoRandom === "boolean")
                    next.wallpaperAutoRandom = wp.autoRandom;
                const mins = Number(wp.intervalMinutes);
                if (isFinite(mins) && mins >= 1)
                    next.wallpaperIntervalMinutes = Math.max(1, Math.min(1440, Math.round(mins)));
                if (typeof wp.transition === "string" && wp.transition.trim().length > 0)
                    next._configWallpaperTransition = wp.transition.trim();
                const dur = Number(wp.transitionDurationMs);
                if (isFinite(dur) && dur >= 0)
                    next._configWallpaperTransitionDurationMs = Math.max(0, Math.min(20000, Math.round(dur)));
            }

            // lock
            if (data.lock && typeof data.lock === "object") {
                const lk = data.lock;
                if (typeof lk.liveWallpaper === "boolean")
                    next.lockLiveWallpaper = lk.liveWallpaper;
                // Wayland encodes the timeout in unsigned 32-bit milliseconds.
                const seconds = lk.liveWallpaperIdleSeconds;
                if (Number.isInteger(seconds) && seconds >= 0 && seconds * 1000 <= 0xffffffff)
                    next.lockLiveWallpaperIdleSeconds = seconds;
                if (typeof lk.quoteIcon === "string")
                    next.lockQuoteIcon = lk.quoteIcon;
                if (typeof lk.quoteTitle === "string")
                    next.lockQuoteTitle = lk.quoteTitle.trim();
                if (typeof lk.quoteSubtitle === "string")
                    next.lockQuoteSubtitle = lk.quoteSubtitle.trim();
            }

            // remote
            if (data.remote && typeof data.remote === "object") {
                if (typeof data.remote.outputName === "string" && data.remote.outputName.trim().length > 0)
                    next.remoteOutputName = data.remote.outputName.trim();
            }

            for (const key of Object.keys(next))
                root[key] = next[key];
            configRevision += 1;
            return true;
        } catch (err) {
            console.warn("Kamimusubi Config: failed to parse config.json:", err);
            return false;
        }
    }

    property var _pendingPatches: ({})
    property var _writing: null
    property bool saveFailed: false
    readonly property bool saving: _writing !== null || saveTransitionProc.running || _queuedTransitionPayload !== null

    function _mergeSections(target, patches) {
        for (const section of Object.keys(patches || {}))
            target[section] = Object.assign({}, target[section], patches[section]);
    }

    function _queueConfigPatch(section, patch) {
        if (!Object.keys(patch).length)
            return;
        const next = Object.assign({}, _pendingPatches);
        next[section] = Object.assign({}, next[section], patch);
        _pendingPatches = next;
        _flushConfigPatches();
    }

    function saveNotificationSettings(opts) {
        if (!opts || typeof opts !== "object")
            return;
        const patch = {};
        for (const key of ["showBanners", "playSounds", "allowCriticalInDnd"]) {
            if (typeof opts[key] === "boolean") {
                root["notifications" + key[0].toUpperCase() + key.slice(1)] = opts[key];
                patch[key] = opts[key];
            }
        }
        if (Array.isArray(opts.mutedApps)) {
            notificationsMutedApps = opts.mutedApps.slice();
            patch.mutedApps = notificationsMutedApps;
        }
        _queueConfigPatch("notifications", patch);
    }

    function saveWallpaperSettings(opts) {
        if (!opts || typeof opts !== "object")
            return;
        const patch = {};
        if (!wallpaperDirOverride && typeof opts.directory === "string" && opts.directory.trim()) {
            wallpaperDir = expandPath(opts.directory);
            patch.directory = (homeDir && wallpaperDir.startsWith(homeDir + "/")) ? ("~" + wallpaperDir.slice(homeDir.length)) : wallpaperDir;
        }
        if (typeof opts.autoRandom === "boolean") {
            wallpaperAutoRandom = opts.autoRandom;
            patch.autoRandom = wallpaperAutoRandom;
        }
        const mins = Number(opts.intervalMinutes);
        if (isFinite(mins) && mins >= 1) {
            wallpaperIntervalMinutes = Math.max(1, Math.min(1440, Math.round(mins)));
            patch.intervalMinutes = wallpaperIntervalMinutes;
        }
        _queueConfigPatch("wallpaper", patch);
    }

    // Session-scoped transition state in $XDG_RUNTIME_DIR (survives shell restarts; auto-resets on reboot)
    property var _queuedTransitionPayload: null

    function saveSessionWallpaperTransition(opts) {
        if (!opts || typeof opts !== "object")
            return;
        if (typeof opts.transition === "string" && opts.transition.trim().length > 0)
            _sessionWallpaperTransition = opts.transition.trim();
        if (opts.transitionDurationMs !== undefined) {
            const dur = Number(opts.transitionDurationMs);
            if (isFinite(dur) && dur >= 0)
                _sessionWallpaperTransitionDurationMs = Math.max(0, Math.min(20000, Math.round(dur)));
        }
        _queuedTransitionPayload = {
            transition: wallpaperTransition,
            durationMs: wallpaperTransitionDurationMs
        };
        _flushSessionTransition();
    }

    function _flushSessionTransition() {
        if (saveTransitionProc.running || !_queuedTransitionPayload)
            return;
        const payload = JSON.stringify(_queuedTransitionPayload);
        _queuedTransitionPayload = null;
        saveTransitionProc.command = ["bash", "-c", "path=\"$1\"; body=\"$2\"; mkdir -p \"$(dirname \"$path\")\"; " + "tmp=\"$path.tmp.$$\"; printf '%s\\n' \"$body\" > \"$tmp\" && mv -f \"$tmp\" \"$path\"", "--", root.wallpaperTransitionStatePath, payload];
        saveTransitionProc.running = true;
    }

    function _applySessionTransitionJson(raw) {
        if (!raw || raw.trim().length === 0) {
            _sessionWallpaperTransition = "";
            _sessionWallpaperTransitionDurationMs = -1;
            return;
        }
        try {
            const data = JSON.parse(raw);
            if (data && typeof data === "object") {
                if (typeof data.transition === "string" && data.transition.trim().length > 0)
                    _sessionWallpaperTransition = data.transition.trim();
                const dur = Number(data.durationMs);
                if (isFinite(dur) && dur >= 0)
                    _sessionWallpaperTransitionDurationMs = Math.max(0, Math.min(20000, Math.round(dur)));
            }
        } catch (err) {}
    }

    Process {
        id: saveTransitionProc
        running: false
        onExited: {
            if (root._queuedTransitionPayload)
                root._flushSessionTransition();
        }
    }

    function retrySave() {
        _flushConfigPatches();
    }

    function _flushConfigPatches() {
        if (_writing !== null || !Object.keys(_pendingPatches).length)
            return;
        saveFailed = false;
        _writing = _pendingPatches;
        _pendingPatches = ({});
        saveConfigProc.command = [root.cli, "__config-patch", "--", configPath, JSON.stringify(_writing)];
        saveConfigProc.running = true;
    }

    Process {
        id: saveConfigProc
        onExited: (code, status) => {
            if (code !== 0 || status !== 0) {
                // Keep the failed batch, with later edits taking precedence on retry.
                root._mergeSections(root._writing, root._pendingPatches);
                root._pendingPatches = root._writing;
                root._writing = null;
                root.saveFailed = true;
                console.warn("Kamimusubi Config: failed to save", root.configPath);
                return;
            }
            root._writing = null;
            if (Object.keys(root._pendingPatches).length)
                root._flushConfigPatches();
            else
                configFile.reload();
        }
    }

    function reload() {
        configFile.reload();
        sessionTransitionFile.reload();
    }

    FileView {
        id: configFile
        path: root.configPath
        watchChanges: true
        printErrors: false
        onLoaded: root.loadFinished(root.applyConfigJson(text()))
        onLoadFailed: root.loadFinished(false)
        onFileChanged: reload()
    }

    FileView {
        id: sessionTransitionFile
        path: root.wallpaperTransitionStatePath
        watchChanges: true
        printErrors: false
        onLoaded: root._applySessionTransitionJson(text())
        onFileChanged: reload()
    }
}
