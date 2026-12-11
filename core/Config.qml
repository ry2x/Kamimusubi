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
    readonly property string shellDir: Quickshell.env("KAMIMUSUBI_DIR") || (homeDir + "/Profile/Kamimusubi")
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
    readonly property string caffeineStatePath: runtimeDir + "/caffeine-mode"
    readonly property string wallpaperTransitionStatePath: runtimeDir + "/wallpaper-transition.json"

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
        { label: "London", tz: "Europe/London" },
        { label: "Brisbane", tz: "Australia/Brisbane" },
        { label: "New York", tz: "America/New_York" },
        { label: "Los Angeles", tz: "America/Los_Angeles" }
    ]

    property string brightnessBackend: "auto" // "auto" | "ddcutil" | "brightnessctl"
    property var batteryShow: "auto"          // "auto" | true | false
    property string weatherLocation: Quickshell.env("KAMIMUSUBI_WEATHER_LOCATION") || ""
    property int notificationsMaxCount: 30
    property bool notificationsShowBanners: true
    property bool notificationsPlaySounds: true
    property bool notificationsAllowCriticalInDnd: false
    property bool notificationsShowWhenLocked: false
    property var notificationsMutedApps: []

    property string appAudioControl: "pavucontrol"
    property string appBluetoothSettings: "blueman-manager"
    property string appWifiSettings: "nm-connection-editor"
    property string appUpdateManager: "kitty --title PacUpdate par_tui"
    property string appSystemMonitor: "missioncenter"
    property string appConfigEditor: "kitty -e nvim"
    property string appGtkSettings: "nwg-look"
    property string appQtSettings: "qt6ct"

    property var worldClocks: defaultWorldClocks

    property string recorderSavePath: homeDir + "/Videos/recordings"
    property string recorderFilenameFormat: "recording_%Y-%m-%d_%H.%M.%S.mp4"
    property bool recorderRecordAudio: true
    property string recorderAudioSource: "system" // "system" | "mic"

    property string profileAvatarPath: homeDir + "/Profile/Profile.png"
    property string profileHandle: ""
    property string profileOs: ""

    property string wallpaperDir: Quickshell.env("MIKAHAYAHI_WALLPAPER_DIR") || (homeDir + "/Pictures/Wallpapers")
    property bool wallpaperAutoRandom: false
    property int wallpaperIntervalMinutes: 60
    property string _configWallpaperTransition: "random"
    property int _configWallpaperTransitionDurationMs: 0
    property string _sessionWallpaperTransition: ""
    property int _sessionWallpaperTransitionDurationMs: -1
    readonly property string wallpaperTransition: _sessionWallpaperTransition.length > 0 ? _sessionWallpaperTransition : _configWallpaperTransition
    readonly property int wallpaperTransitionDurationMs: _sessionWallpaperTransitionDurationMs >= 0 ? _sessionWallpaperTransitionDurationMs : _configWallpaperTransitionDurationMs
    property string remoteOutputName: "RMT-1"

    property int configRevision: 0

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

    function launchCommand(cmdStr) {
        if (!cmdStr || typeof cmdStr !== "string" || cmdStr.trim().length === 0)
            return;
        Quickshell.execDetached(["bash", "-c", "exec " + cmdStr.trim()]);
    }

    function _resetDefaults() {
        brightnessBackend = "auto";
        batteryShow = "auto";
        weatherLocation = Quickshell.env("KAMIMUSUBI_WEATHER_LOCATION") || "";
        notificationsMaxCount = 30;
        notificationsShowBanners = true;
        notificationsPlaySounds = true;
        notificationsAllowCriticalInDnd = false;
        notificationsShowWhenLocked = false;
        notificationsMutedApps = [];
        appAudioControl = "pavucontrol";
        appBluetoothSettings = "blueman-manager";
        appWifiSettings = "nm-connection-editor";
        appUpdateManager = "kitty --title PacUpdate par_tui";
        appSystemMonitor = "missioncenter";
        appConfigEditor = "kitty -e nvim";
        appGtkSettings = "nwg-look";
        appQtSettings = "qt6ct";
        worldClocks = defaultWorldClocks;
        recorderSavePath = homeDir + "/Videos/recordings";
        recorderFilenameFormat = "recording_%Y-%m-%d_%H.%M.%S.mp4";
        recorderRecordAudio = true;
        recorderAudioSource = "system";
        profileAvatarPath = homeDir + "/Profile/Profile.png";
        profileHandle = "";
        profileOs = "";
        wallpaperDir = Quickshell.env("MIKAHAYAHI_WALLPAPER_DIR") || (homeDir + "/Pictures/Wallpapers");
        wallpaperAutoRandom = false;
        wallpaperIntervalMinutes = 60;
        _configWallpaperTransition = "random";
        _configWallpaperTransitionDurationMs = 0;
        remoteOutputName = "RMT-1";
    }

    function applyConfigJson(raw) {
        _resetDefaults();
        if (!raw || raw.trim().length === 0) {
            configRevision += 1;
            return;
        }
        try {
            const data = JSON.parse(raw);
            if (!data || typeof data !== "object")
                return;

            // brightness
            if (data.brightness && typeof data.brightness === "object") {
                const b = data.brightness.backend;
                if (b === "auto" || b === "ddcutil" || b === "brightnessctl")
                    brightnessBackend = b;
            }

            // battery
            if (data.battery && typeof data.battery === "object") {
                const s = data.battery.show;
                if (s === "auto" || s === true || s === false)
                    batteryShow = s;
            }

            // weather
            if (data.weather && typeof data.weather === "object" && typeof data.weather.location === "string") {
                const envLoc = Quickshell.env("KAMIMUSUBI_WEATHER_LOCATION") || "";
                weatherLocation = envLoc.length > 0 ? envLoc : data.weather.location.trim();
            }

            // notifications
            if (data.notifications && typeof data.notifications === "object") {
                const nf = data.notifications;
                const n = Number(nf.maxCount);
                if (isFinite(n) && n >= 1)
                    notificationsMaxCount = Math.max(1, Math.min(200, Math.round(n)));
                if (typeof nf.showBanners === "boolean")
                    notificationsShowBanners = nf.showBanners;
                if (typeof nf.playSounds === "boolean")
                    notificationsPlaySounds = nf.playSounds;
                if (typeof nf.allowCriticalInDnd === "boolean")
                    notificationsAllowCriticalInDnd = nf.allowCriticalInDnd;
                if (typeof nf.showWhenLocked === "boolean")
                    notificationsShowWhenLocked = nf.showWhenLocked;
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
                    notificationsMutedApps = mlist;
                }
            }

            // externalApps
            if (data.externalApps && typeof data.externalApps === "object") {
                const ea = data.externalApps;
                if (typeof ea.audioControl === "string" && ea.audioControl.trim().length > 0)
                    appAudioControl = ea.audioControl.trim();
                if (typeof ea.bluetoothSettings === "string" && ea.bluetoothSettings.trim().length > 0)
                    appBluetoothSettings = ea.bluetoothSettings.trim();
                if (typeof ea.wifiSettings === "string" && ea.wifiSettings.trim().length > 0)
                    appWifiSettings = ea.wifiSettings.trim();
                if (typeof ea.updateManager === "string" && ea.updateManager.trim().length > 0)
                    appUpdateManager = ea.updateManager.trim();
                if (typeof ea.systemMonitor === "string" && ea.systemMonitor.trim().length > 0)
                    appSystemMonitor = ea.systemMonitor.trim();
                if (typeof ea.configEditor === "string" && ea.configEditor.trim().length > 0)
                    appConfigEditor = ea.configEditor.trim();
                if (typeof ea.gtkSettings === "string" && ea.gtkSettings.trim().length > 0)
                    appGtkSettings = ea.gtkSettings.trim();
                if (typeof ea.qtSettings === "string" && ea.qtSettings.trim().length > 0)
                    appQtSettings = ea.qtSettings.trim();
            }

            // worldClocks
            if (Array.isArray(data.worldClocks)) {
                const parsedClocks = [];
                for (let i = 0; i < data.worldClocks.length && parsedClocks.length < 8; i++) {
                    const entry = data.worldClocks[i];
                    if (entry && typeof entry.label === "string" && typeof entry.tz === "string"
                        && entry.label.trim().length > 0 && entry.tz.trim().length > 0) {
                        parsedClocks.push({
                            label: entry.label.trim(),
                            tz: entry.tz.trim()
                        });
                    }
                }
                if (parsedClocks.length > 0)
                    worldClocks = parsedClocks;
            }

            // recorder
            if (data.recorder && typeof data.recorder === "object") {
                const rec = data.recorder;
                if (typeof rec.savePath === "string" && rec.savePath.trim().length > 0)
                    recorderSavePath = expandPath(rec.savePath);
                if (typeof rec.filenameFormat === "string" && rec.filenameFormat.trim().length > 0)
                    recorderFilenameFormat = rec.filenameFormat.trim();
                if (typeof rec.recordAudio === "boolean")
                    recorderRecordAudio = rec.recordAudio;
                if (rec.audioSource === "system" || rec.audioSource === "mic")
                    recorderAudioSource = rec.audioSource;
            }

            // profile
            if (data.profile && typeof data.profile === "object") {
                const pr = data.profile;
                if (typeof pr.avatarPath === "string")
                    profileAvatarPath = expandPath(pr.avatarPath);
                if (typeof pr.handle === "string")
                    profileHandle = pr.handle.trim();
                if (typeof pr.os === "string")
                    profileOs = pr.os.trim();
            }

            // wallpaper
            if (data.wallpaper && typeof data.wallpaper === "object") {
                const wp = data.wallpaper;
                if (typeof wp.directory === "string" && wp.directory.trim().length > 0)
                    wallpaperDir = expandPath(wp.directory);
                if (typeof wp.autoRandom === "boolean")
                    wallpaperAutoRandom = wp.autoRandom;
                const mins = Number(wp.intervalMinutes);
                if (isFinite(mins) && mins >= 1)
                    wallpaperIntervalMinutes = Math.max(1, Math.min(1440, Math.round(mins)));
                if (typeof wp.transition === "string" && wp.transition.trim().length > 0)
                    _configWallpaperTransition = wp.transition.trim();
                const dur = Number(wp.transitionDurationMs);
                if (isFinite(dur) && dur >= 0)
                    _configWallpaperTransitionDurationMs = Math.max(0, Math.min(20000, Math.round(dur)));
            }

            // remote
            if (data.remote && typeof data.remote === "object") {
                if (typeof data.remote.outputName === "string" && data.remote.outputName.trim().length > 0)
                    remoteOutputName = data.remote.outputName.trim();
            }
        } catch (err) {
            console.warn("Kamimusubi Config: failed to parse config.json:", err);
        }
        configRevision += 1;
    }

    property var _pendingPatches: ({})
    readonly property bool saving: saveConfigProc.running || Object.keys(_pendingPatches).length > 0 || saveTransitionProc.running || _queuedTransitionPayload !== null

    function _queueConfigPatch(section, patch) {
        const next = Object.assign({}, _pendingPatches);
        next[section] = Object.assign({}, next[section] || {}, patch);
        _pendingPatches = next;
        _flushConfigPatches();
    }

    function saveNotificationSettings(opts) {
        if (!opts || typeof opts !== "object")
            return;
        if (typeof opts.showBanners === "boolean")
            notificationsShowBanners = opts.showBanners;
        if (typeof opts.playSounds === "boolean")
            notificationsPlaySounds = opts.playSounds;
        if (typeof opts.allowCriticalInDnd === "boolean")
            notificationsAllowCriticalInDnd = opts.allowCriticalInDnd;
        if (typeof opts.showWhenLocked === "boolean")
            notificationsShowWhenLocked = opts.showWhenLocked;
        if (Array.isArray(opts.mutedApps))
            notificationsMutedApps = opts.mutedApps.slice();
        _queueConfigPatch("notifications", {
            maxCount: notificationsMaxCount,
            showBanners: notificationsShowBanners,
            playSounds: notificationsPlaySounds,
            allowCriticalInDnd: notificationsAllowCriticalInDnd,
            showWhenLocked: notificationsShowWhenLocked,
            mutedApps: notificationsMutedApps
        });
    }

    function saveWallpaperSettings(opts) {
        if (!opts || typeof opts !== "object")
            return;
        if (typeof opts.directory === "string" && opts.directory.trim().length > 0)
            wallpaperDir = expandPath(opts.directory);
        if (typeof opts.autoRandom === "boolean")
            wallpaperAutoRandom = opts.autoRandom;
        if (opts.intervalMinutes !== undefined) {
            const mins = Number(opts.intervalMinutes);
            if (isFinite(mins) && mins >= 1)
                wallpaperIntervalMinutes = Math.max(1, Math.min(1440, Math.round(mins)));
        }
        const dirForFile = (homeDir && wallpaperDir.startsWith(homeDir + "/"))
            ? ("~" + wallpaperDir.slice(homeDir.length))
            : wallpaperDir;
        _queueConfigPatch("wallpaper", {
            directory: dirForFile,
            autoRandom: wallpaperAutoRandom,
            intervalMinutes: wallpaperIntervalMinutes
        });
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
        saveTransitionProc.command = [
            "bash", "-c",
            "path=\"$1\"; body=\"$2\"; mkdir -p \"$(dirname \"$path\")\"; " +
            "tmp=\"$path.tmp.$$\"; printf '%s\\n' \"$body\" > \"$tmp\" && mv -f \"$tmp\" \"$path\"",
            "--", root.wallpaperTransitionStatePath, payload
        ];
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

    function _flushConfigPatches() {
        if (saveConfigProc.running)
            return;
        const keys = Object.keys(_pendingPatches);
        if (keys.length === 0)
            return;
        const batch = _pendingPatches;
        _pendingPatches = ({});
        saveConfigProc.command = [
            "python3", "-c",
            "import json, os, sys; " +
            "cfg = os.path.realpath(sys.argv[1]); " +
            "sections = json.loads(sys.argv[2]); " +
            "os.makedirs(os.path.dirname(cfg), exist_ok=True); " +
            "data = {}; " +
            "if os.path.exists(cfg):\n" +
            "    try:\n" +
            "        with open(cfg, 'r', encoding='utf-8') as f: data = json.load(f)\n" +
            "    except Exception: data = {}\n" +
            "if not isinstance(data, dict): data = {}\n" +
            "for sec, patch in sections.items():\n" +
            "    cur = data.get(sec)\n" +
            "    if not isinstance(cur, dict): cur = {}\n" +
            "    cur.update(patch)\n" +
            "    data[sec] = cur\n" +
            "tmp = cfg + '.tmp.' + str(os.getpid())\n" +
            "with open(tmp, 'w', encoding='utf-8') as f:\n" +
            "    json.dump(data, f, ensure_ascii=False, indent=4)\n" +
            "    f.write('\\n')\n" +
            "os.replace(tmp, cfg)",
            root.configPath,
            JSON.stringify(batch)
        ];
        saveConfigProc.running = true;
    }

    Process {
        id: saveConfigProc
        running: false
        onExited: code => {
            if (code !== 0)
                console.warn("Kamimusubi Config: failed to persist config.json (exit " + code + ")");
            if (Object.keys(root._pendingPatches).length > 0)
                root._flushConfigPatches();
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
        onLoaded: root.applyConfigJson(text())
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
