import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import Quickshell.Services.Pam
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import "../../core"
import "../../services"

// Penpot 11 / Lock Screen (QS / Dark + GUIDE / Player & status, Matugen Theme-driven)
Item {
    id: root

    // Shared lock state synchronized across all locked monitor surfaces
    property string mode: "ambient" // "ambient" | "password"
    // Monitor currently displaying password input (latched on open; never follows cursor while open)
    property string activePasswordScreen: ""
    // Last monitor that saw active pointer entry/motion while locked (armed after initial surface map)
    property string pointerMovedScreen: ""
    property bool pointerTrackingArmed: false
    property string password: ""
    property bool authenticating: false
    property bool unlocking: false
    property string errorMessage: ""
    property int failedAttempts: 0
    property int shakeNonce: 0

    // Keyboard layout & Caps Lock state (polled only while locked)
    property string kbLayout: "US"
    property bool capsLock: false

    // Background wallpaper URL (resolved on lock)
    property string wallpaperSource: ""

    // User identity & avatar (~/.face default via Config.profileAvatarPath)
    readonly property string userHandle: {
        if (Config.profileHandle && Config.profileHandle.trim().length > 0)
            return Config.profileHandle.trim();
        const u = Quickshell.env("USER") || "user";
        return "@" + u;
    }

    readonly property string avatarSource: {
        const p = Config.profileAvatarPath || "";
        if (!p)
            return "";
        if (p.startsWith("file://"))
            return p;
        return "file://" + p;
    }

    // Audio state (PipeWire default output sink & input microphone source)
    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property var audioSource: Pipewire.defaultAudioSource
    PwObjectTracker {
        objects: [root.audioSink, root.audioSource].filter(o => !!o)
    }
    readonly property bool audioAvailable: !!(audioSink && audioSink.audio)
    readonly property real volume: audioAvailable && !isNaN(audioSink.audio.volume) ? Math.max(0.0, Math.min(1.5, audioSink.audio.volume)) : 0.0
    readonly property int volumePercent: Math.round(volume * 100)
    readonly property bool muted: !!(audioAvailable && audioSink.audio.muted)

    readonly property bool micAvailable: !!(audioSource && audioSource.audio)
    readonly property real micVolume: micAvailable && !isNaN(audioSource.audio.volume) ? Math.max(0.0, Math.min(1.5, audioSource.audio.volume)) : 0.0
    readonly property int micVolumePercent: Math.round(micVolume * 100)
    readonly property bool micMuted: !!(micAvailable && audioSource.audio.muted)
    readonly property string micDeviceName: {
        if (!audioSource)
            return "Microphone";
        return audioSource.nickname || audioSource.description || audioSource.name || "Microphone";
    }

    // GUIDE contract: scroll up unmutes and raises (+5%, up to 150%); scroll down lowers (-5%) while preserving mute
    function stepVolume(deltaPercent) {
        if (!audioAvailable)
            return;
        if (deltaPercent > 0) {
            if (audioSink.audio.muted)
                audioSink.audio.muted = false;
            audioSink.audio.volume = Math.min(1.5, Math.max(0.0, audioSink.audio.volume + deltaPercent / 100.0));
        } else if (deltaPercent < 0) {
            audioSink.audio.volume = Math.min(1.5, Math.max(0.0, audioSink.audio.volume + deltaPercent / 100.0));
        }
    }

    function toggleMute() {
        if (!audioAvailable)
            return;
        audioSink.audio.muted = !audioSink.audio.muted;
    }

    function stepMicVolume(deltaPercent) {
        if (!micAvailable)
            return;
        if (deltaPercent > 0) {
            if (audioSource.audio.muted)
                audioSource.audio.muted = false;
            audioSource.audio.volume = Math.min(1.5, Math.max(0.0, audioSource.audio.volume + deltaPercent / 100.0));
        } else if (deltaPercent < 0) {
            audioSource.audio.volume = Math.min(1.5, Math.max(0.0, audioSource.audio.volume + deltaPercent / 100.0));
        }
    }

    function toggleMicMute() {
        if (!micAvailable)
            return;
        audioSource.audio.muted = !audioSource.audio.muted;
    }

    // Wi-Fi state (privacy: never expose SSID while locked)
    readonly property var wifiDevice: {
        const devs = Networking.devices.values;
        for (let i = 0; i < devs.length; i++) {
            if (devs[i].type === DeviceType.Wifi)
                return devs[i];
        }
        return null;
    }
    readonly property var connectedWifiNet: {
        if (!wifiDevice || !wifiDevice.connected || !wifiDevice.networks)
            return null;
        const nets = wifiDevice.networks.values;
        for (let i = 0; i < nets.length; i++) {
            if (nets[i].connected)
                return nets[i];
        }
        return null;
    }
    readonly property bool wifiConnected: !!(wifiDevice && wifiDevice.connected)
    readonly property int wifiSignalPercent: connectedWifiNet ? Math.round((connectedWifiNet.signalStrength || 0) * 100) : 0
    readonly property string wifiSignalLabel: {
        if (!wifiConnected)
            return "Not connected";
        if (wifiSignalPercent >= 75)
            return "Excellent";
        if (wifiSignalPercent >= 50)
            return "Good";
        if (wifiSignalPercent >= 25)
            return "Fair";
        return "Weak";
    }

    // Notifications (privacy: count only via resident shell tmpfs state; never instantiates NotificationServer here)
    property int notificationCount: 0
    readonly property string notificationCountText: notificationCount === 1
        ? "1 notification"
        : (notificationCount + " notifications")

    // Weather snapshot published by resident WeatherService (instant 0ms render with zero network wait)
    property bool weatherAvailable: false
    property string weatherTempText: ""
    property string weatherIconName: "cloud"

    function _parseNotifCount(raw) {
        const v = parseInt((raw || "").trim(), 10);
        notificationCount = (!isNaN(v) && v >= 0) ? v : 0;
    }

    function _parseWeatherSnapshot(raw) {
        if (!raw || raw.trim().length === 0)
            return;
        try {
            const d = JSON.parse(raw);
            if (d && typeof d === "object") {
                weatherAvailable = !!d.available;
                if (typeof d.tempText === "string")
                    weatherTempText = d.tempText;
                if (typeof d.iconName === "string" && d.iconName.length > 0)
                    weatherIconName = d.iconName;
            }
        } catch (err) {}
    }

    FileView {
        id: notifCountFile
        path: Config.notificationCountStatePath
        watchChanges: true
        printErrors: false
        onLoaded: root._parseNotifCount(text())
        onFileChanged: reload()
    }

    FileView {
        id: weatherSnapFile
        path: Config.weatherLockStatePath
        watchChanges: true
        printErrors: false
        onLoaded: root._parseWeatherSnapshot(text())
        onFileChanged: reload()
    }

    // Periodic lightweight reload handles atomic mv-f replacements on tmpfs while locked
    Timer {
        interval: 2000
        running: ShellState.locked
        repeat: true
        onTriggered: {
            notifCountFile.reload();
            weatherSnapFile.reload();
        }
    }

    // Battery detail formatted cleanly for lock tooltip ("4 h 25 min remaining" or empty when unknown)
    readonly property string batteryRemainingDetail: {
        if (!BatteryService.ready || !BatteryService.dev)
            return "";
        const secs = BatteryService.isCharging
            ? (BatteryService.dev.timeToFull || 0)
            : (BatteryService.dev.timeToEmpty || 0);
        if (!secs || secs <= 0)
            return "";
        const hrs = Math.floor(secs / 3600);
        const mins = Math.floor((secs % 3600) / 60);
        const suffix = BatteryService.isCharging ? "until full" : "remaining";
        if (hrs > 0 && mins > 0)
            return hrs + " h " + mins + " min " + suffix;
        if (hrs > 0)
            return hrs + " h " + suffix;
        return mins + " min " + suffix;
    }

    // Active MPRIS player (Quiet state hides card when null)
    readonly property var players: Mpris.players.values
    readonly property var player: {
        if (!players || players.length === 0)
            return null;
        if (ShellState.selectedMediaPlayer.length > 0) {
            for (let i = 0; i < players.length; i++) {
                if (players[i] && players[i].identity === ShellState.selectedMediaPlayer)
                    return players[i];
            }
        }
        for (let i = 0; i < players.length; i++) {
            if (players[i] && players[i].isPlaying)
                return players[i];
        }
        return players[0];
    }
    readonly property bool mediaPlaying: !!(player && player.isPlaying)
    property real mediaPosition: 0
    readonly property real mediaLength: (player && player.length > 0) ? player.length : 0

    function _syncMediaPosition() {
        mediaPosition = (player && !isNaN(player.position) && player.position >= 0) ? player.position : 0;
    }

    onPlayerChanged: _syncMediaPosition()

    // GUIDE contract: playback position advances while playing (even when muted) and pauses when paused
    Timer {
        interval: 1000
        running: ShellState.locked && !!root.player && root.mediaPlaying
        repeat: true
        triggeredOnStart: true
        onTriggered: root._syncMediaPosition()
    }

    // GUIDE contract: run 40-band CAVA only while locked, playing, and unmuted; flat low bars when paused/muted
    Binding {
        when: ShellState.locked
        target: CavaService
        property: "active"
        value: !!root.player && root.mediaPlaying && !root.muted
    }

    Timer {
        id: pointerArmTimer
        interval: 220
        repeat: false
        onTriggered: root.pointerTrackingArmed = true
    }

    function _hasScreen(name) {
        if (!name || name.length === 0)
            return false;
        const screens = Quickshell.screens;
        if (!screens)
            return false;
        for (let i = 0; i < screens.length; i++) {
            if (screens[i] && screens[i].name === name)
                return true;
        }
        return false;
    }

    function resolveTargetScreen(fallbackName) {
        if (_hasScreen(pointerMovedScreen))
            return pointerMovedScreen;
        const hyprName = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        if (_hasScreen(hyprName))
            return hyprName;
        if (_hasScreen(fallbackName))
            return fallbackName;
        const screens = Quickshell.screens;
        return (screens && screens.length > 0 && screens[0]) ? screens[0].name : "";
    }

    function openPasswordMode(initialChar, screenName) {
        if (authenticating || unlocking)
            return;
        const target = (screenName && _hasScreen(screenName))
            ? screenName
            : resolveTargetScreen(screenName);
        if (target.length > 0)
            activePasswordScreen = target;
        if (mode !== "password") {
            mode = "password";
            errorMessage = "";
        }
        if (initialChar && initialChar.length > 0) {
            password += initialChar;
            errorMessage = "";
        }
        idleReturnTimer.restart();
    }

    function appendPasswordChar(ch) {
        if (authenticating || unlocking || !ch || ch.length === 0)
            return;
        password += ch;
        if (errorMessage.length > 0)
            errorMessage = "";
        idleReturnTimer.restart();
    }

    function backspacePassword() {
        if (authenticating || unlocking)
            return;
        if (password.length > 0) {
            password = password.slice(0, -1);
            if (errorMessage.length > 0)
                errorMessage = "";
        }
        idleReturnTimer.restart();
    }

    function returnToAmbient() {
        if (authenticating || unlocking)
            return;
        password = "";
        errorMessage = "";
        mode = "ambient";
        activePasswordScreen = "";
        idleReturnTimer.stop();
    }

    function handleSurfaceDestroyed(screenName) {
        if (!screenName || screenName.length === 0)
            return;
        if (pointerMovedScreen === screenName)
            pointerMovedScreen = "";
        if (mode === "password" && activePasswordScreen === screenName) {
            const hyprName = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
            if (hyprName && hyprName !== screenName && _hasScreen(hyprName)) {
                activePasswordScreen = hyprName;
                return;
            }
            const screens = Quickshell.screens || [];
            for (let i = 0; i < screens.length; i++) {
                if (screens[i] && screens[i].name && screens[i].name !== screenName) {
                    activePasswordScreen = screens[i].name;
                    return;
                }
            }
            activePasswordScreen = "";
        }
    }

    function updatePassword(nextText) {
        if (authenticating || unlocking)
            return;
        password = nextText;
        if (nextText.length > 0 && errorMessage.length > 0)
            errorMessage = "";
        idleReturnTimer.restart();
    }

    // Return to clean Ambient screen after 25s of inactivity when password field is empty
    Timer {
        id: idleReturnTimer
        interval: 25000
        repeat: false
        onTriggered: {
            if (ShellState.locked && root.mode === "password" && root.password.length === 0 && !root.authenticating)
                root.returnToAmbient();
        }
    }

    // PAM authentication (starts fresh per submit so overnight locks never expire PAM conversations)
    property var _pendingPassword: null

    function submitPassword() {
        if (!ShellState.locked || authenticating || unlocking)
            return;
        if (password.length === 0) {
            errorMessage = "Enter your password.";
            shakeNonce += 1;
            return;
        }
        const pw = password;
        password = "";
        errorMessage = "";
        authenticating = true;
        _pendingPassword = pw;
        idleReturnTimer.stop();

        if (pam.active)
            pam.abort();
        pamTimeoutTimer.restart();
        pam.start();
        if (pam.responseRequired && _pendingPassword !== null) {
            const secret = _pendingPassword;
            _pendingPassword = null;
            pam.respond(secret);
        }
    }

    Timer {
        id: pamTimeoutTimer
        interval: 12000
        repeat: false
        onTriggered: {
            if (root.authenticating) {
                if (pam.active)
                    pam.abort();
                root.authenticating = false;
                root._pendingPassword = null;
                root.errorMessage = "Authentication timed out. Try again.";
                root.shakeNonce += 1;
            }
        }
    }

    Timer {
        id: unlockFinishTimer
        interval: 460
        repeat: false
        onTriggered: {
            root.unlocking = false;
            root.mode = "ambient";
            root.activePasswordScreen = "";
            ShellState.locked = false;
        }
    }

    PamContext {
        id: pam
        configDirectory: "/etc/pam.d"
        config: "login"

        onResponseRequiredChanged: {
            if (pam.responseRequired && root._pendingPassword !== null) {
                const secret = root._pendingPassword;
                root._pendingPassword = null;
                pam.respond(secret);
            }
        }

        onCompleted: result => {
            pamTimeoutTimer.stop();
            root.authenticating = false;
            root._pendingPassword = null;
            if (result === PamResult.Success) {
                root.password = "";
                root.errorMessage = "";
                root.failedAttempts = 0;
                root.unlocking = true;
                unlockFinishTimer.restart();
            } else {
                root.failedAttempts += 1;
                root.errorMessage = (result === PamResult.MaxTries)
                    ? "Too many attempts. Try again."
                    : "Incorrect password. Try again.";
                root.shakeNonce += 1;
                idleReturnTimer.restart();
            }
        }
    }

    // Resolve wallpaper path proactively (at startup, on wallpaper/theme change, and on lock)
    // so LockSurface always renders the current wallpaper from frame 0 with zero stale flash.
    function _setWallpaperPath(path) {
        const p = (path || "").trim();
        if (!p)
            return;
        if (p.startsWith("file://"))
            wallpaperSource = p;
        else
            wallpaperSource = "file://" + p.split("/").map(seg => encodeURIComponent(seg)).join("/");
    }

    function refreshWallpaper() {
        currentWpFile.reload();
        if (!wpResolveProc.running)
            wpResolveProc.running = true;
    }

    FileView {
        id: currentWpFile
        path: {
            const st = Quickshell.env("XDG_STATE_HOME");
            const base = (st && st.length > 0) ? st : (Config.homeDir + "/.local/state");
            return base + "/mikahayahi/theme/current-wallpaper";
        }
        watchChanges: true
        printErrors: false
        onLoaded: {
            const line = (text() || "").split("\n")[0].trim();
            if (line.length > 0)
                root._setWallpaperPath(line);
        }
        onFileChanged: reload()
    }

    Connections {
        target: Theme
        function onLoadFinished(success) {
            if (success)
                root.refreshWallpaper();
        }
    }

    Component.onCompleted: {
        refreshWallpaper();
        notifCountFile.reload();
        weatherSnapFile.reload();
        _syncMediaPosition();
        if (ShellState.locked && !pointerTrackingArmed && !pointerArmTimer.running)
            pointerArmTimer.restart();
    }

    Process {
        id: wpResolveProc
        command: ["bash", "-c",
            "for f in \"${XDG_STATE_HOME:-$HOME/.local/state}/mikahayahi/theme/current-wallpaper\" \"$HOME/.local/state/rystal-shell/theme/current-wallpaper\"; do " +
            "  if [ -s \"$f\" ]; then head -n 1 \"$f\"; exit 0; fi; " +
            "done; " +
            "[ -L \"$HOME/.local/share/bg\" ] && readlink -f -- \"$HOME/.local/share/bg\" || true"
        ]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (this.text && this.text.trim().length > 0)
                    root._setWallpaperPath(this.text.trim());
            }
        }
    }

    function _formatKeymap(raw) {
        const s = (raw || "").trim();
        if (!s)
            return "US";
        const low = s.toLowerCase();
        if (low.indexOf("japanese") >= 0 || low.indexOf("japan") >= 0)
            return "JP";
        if (low.indexOf("english (us") >= 0 || low === "us")
            return "US";
        if (low.indexOf("english (uk") >= 0 || low === "gb")
            return "UK";
        const paren = s.match(/\(([^)]+)\)/);
        if (paren && paren[1].length <= 4)
            return paren[1].toUpperCase();
        return s.slice(0, 2).toUpperCase();
    }

    Process {
        id: kbStateProc
        command: ["bash", "-c",
            "hyprctl devices -j 2>/dev/null | jq -r '(.keyboards | map(select(.main == true)) | .[0] // .keyboards[0]) | \"\\(.active_keymap // \"\")\\t\\(.capsLock // false)\"' 2>/dev/null || true"
        ]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const line = (this.text || "").trim();
                if (!line)
                    return;
                const parts = line.split("\t");
                if (parts.length >= 1 && parts[0])
                    root.kbLayout = root._formatKeymap(parts[0]);
                if (parts.length >= 2)
                    root.capsLock = (parts[1].trim() === "true");
            }
        }
    }

    Timer {
        id: kbPollTimer
        interval: 350
        running: ShellState.locked
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!kbStateProc.running)
                kbStateProc.running = true;
        }
    }

    Connections {
        target: ShellState
        function onLockedChanged() {
            if (ShellState.locked) {
                unlockFinishTimer.stop();
                root.unlocking = false;
                root.mode = "ambient";
                root.activePasswordScreen = "";
                root.pointerMovedScreen = "";
                root.pointerTrackingArmed = false;
                pointerArmTimer.restart();
                root.password = "";
                root.errorMessage = "";
                root.authenticating = false;
                root.failedAttempts = 0;
                root._pendingPassword = null;
                root._syncMediaPosition();
                root.refreshWallpaper();
                if (!kbStateProc.running)
                    kbStateProc.running = true;
            } else {
                unlockFinishTimer.stop();
                idleReturnTimer.stop();
                pointerArmTimer.stop();
                root.pointerTrackingArmed = false;
                root.activePasswordScreen = "";
                root.pointerMovedScreen = "";
                root.unlocking = false;
                root.password = "";
                root.errorMessage = "";
                root.authenticating = false;
                root._pendingPassword = null;
                if (pam.active)
                    pam.abort();
            }
        }
    }

    // Only the compositor can confirm coverage of every output. Bind the
    // acknowledgement to this runner so a stale marker cannot satisfy a retry.
    Process {
        id: publishReady
        command: ["bash", "-c", '[[ -n "$1" ]] && printf "%s\\n" "$1" > "$2"',
                  "--", Quickshell.env("KAMIMUSUBI_LOCK_PID") || "", Config.lockReadyPath]
    }

    WlSessionLock {
        id: sessionLock
        locked: ShellState.locked
        onSecureStateChanged: {
            if (secure)
                publishReady.running = true;
        }

        surface: Component {
            LockSurface {
                controller: root
            }
        }
    }
}
