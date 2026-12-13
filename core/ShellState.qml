pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Singleton {
    id: root

    // Active overlay panel: "" | "launcher" | "control-center" | "notifications" | "wallpaper" | "clipboard" | "tray"
    property string activePanel: ""
    property string controlCenterSubpage: "home"
    property bool trayOpenFcitxMenu: false
    property bool standaloneModal: false
    property string _observedLock: "unlocked"
    property string _lockError: ""
    readonly property string lockStatus: _observedLock === "locked" || _observedLock === "fallback"
        ? _observedLock : (_lockError || (lockRequest.running ? "starting" : _observedLock))
    // Suppress banners from the start of the request, including during fallback.
    property bool locked: lockRequest.running || _observedLock !== "unlocked"

    function lockScreen() {
        closePanels();
        hideTooltip();
        osdVisible = false;
        if (standaloneModal) {
            locked = true;
            return;
        }
        if (!lockRequest.running) {
            _lockError = "";
            lockRequest.running = true;
        }
    }

    Process {
        id: lockRequest
        command: ["bash", Quickshell.shellPath("scripts/launch-lock.sh"),
                  Quickshell.shellPath("").replace(/\/+$/, "")]
        onExited: (code, status) => {
            if (code !== 0 || status !== 0) {
                root._lockError = code === 2 ? "timeout" : "failed";
                root.showOsd("lock", "Lock", 0, code === 2 ? "Not confirmed" : "Failed", false, true);
            }
            root._syncLockStateFromSystem();
        }
    }

    onLockedChanged: {
        if (locked && !standaloneModal) {
            closePanels();
            hideTooltip();
            osdVisible = false;
        }
    }

    // Track lock state across process boundaries & resident shell restarts via $XDG_RUNTIME_DIR/kamimusubi/lock.state
    function _syncLockStateFromSystem() {
        if (standaloneModal || lockProbeProc.running)
            return;
        lockProbeProc.running = true;
    }

    Process {
        id: lockProbeProc
        command: ["bash", Quickshell.shellPath("scripts/launch-lock.sh"), "--status"]
        stdout: StdioCollector {
            onStreamFinished: {
                const state = this.text.trim();
                if (root.standaloneModal || !state)
                    return;
                root._observedLock = state;
                if (state === "locked" || state === "fallback")
                    root._lockError = "";
            }
        }
    }

    FileView {
        id: lockStateFile
        path: Config.lockStatePath
        watchChanges: !root.standaloneModal
        printErrors: false
        onLoaded: root._syncLockStateFromSystem()
        onLoadFailed: root._syncLockStateFromSystem()
        onFileChanged: root._syncLockStateFromSystem()
    }

    // Lightweight fallback poll handles atomic create/unlink events in tmpfs & detects lock exit cleanly
    Timer {
        interval: root.locked ? 500 : 1500
        running: !root.standaloneModal
        repeat: true
        triggeredOnStart: true
        onTriggered: root._syncLockStateFromSystem()
    }

    readonly property var isolatedModalPanels: ["launcher", "clipboard", "wallpaper"]
    property var _pendingModal: null

    function isIsolatedModal(name) {
        return isolatedModalPanels.indexOf(name) >= 0;
    }

    function _launchModal(name, screenName) {
        modalProc.modalName = name;
        modalProc.command = [
            "env",
            "QSG_RHI_BACKEND=vulkan",
            "MALLOC_CONF=narenas:2,dirty_decay_ms:500,muzzy_decay_ms:500",
            "KAMIMUSUBI_MONITOR=" + (screenName || ""),
            "/usr/bin/qs", "-p", Quickshell.shellPath("modal-" + name + ".qml")
        ];
        modalProc.running = true;
    }

    function _stopModal() {
        _pendingModal = null;
        if (modalProc.running)
            modalProc.running = false;
        modalProc.modalName = "";
    }

    Process {
        id: modalProc
        property string modalName: ""
        running: false
        onExited: (code, status) => {
            const finishedName = modalName;
            modalName = "";
            if (root._pendingModal) {
                const next = root._pendingModal;
                root._pendingModal = null;
                root.panelScreenName = next.screen;
                root.activePanel = next.name;
                root._launchModal(next.name, next.screen);
                return;
            }
            if (root.activePanel === finishedName) {
                root.activePanel = "";
                root.panelScreenName = "";
            }
        }
    }

    // Locked screen name for the currently open panel (does not follow monitor focus changes)
    property string panelScreenName: ""

    // Registered Bar PanelWindows so HyprlandFocusGrab allows seamless switching via bar buttons
    property var barWindows: []

    function registerBarWindow(win) {
        if (!win) return;
        const next = barWindows.filter(w => w && w !== win);
        next.push(win);
        barWindows = next;
    }

    function unregisterBarWindow(win) {
        barWindows = barWindows.filter(w => w && w !== win);
    }

    function focusGrabWindows(ownWindows) {
        const list = [];
        for (let i = 0; i < ownWindows.length; i++) {
            if (ownWindows[i]) list.push(ownWindows[i]);
        }
        for (let j = 0; j < barWindows.length; j++) {
            if (barWindows[j] && list.indexOf(barWindows[j]) < 0)
                list.push(barWindows[j]);
        }
        return list;
    }

    function _resolveScreenName(explicitName) {
        if (explicitName && explicitName.length > 0)
            return explicitName;
        if (Hyprland.focusedMonitor && Hyprland.focusedMonitor.name)
            return Hyprland.focusedMonitor.name;
        const screens = Quickshell.screens;
        return screens && screens.length > 0 ? screens[0].name : "";
    }

    // On-demand remote desktop display state (RMT-1)
    property bool remoteActive: false
    // Temporarily pause wallpaper auto-random rotation (e.g. during Hyprland Game Mode)
    property bool wallpaperAutoPaused: false

    // Status indicators shared across bar & overlays
    property int unreadNotifications: 0
    property bool dndEnabled: false
    property bool recordingActive: false

    // Penpot 27 / CC Caffeine modes: Active -> Remote -> Inactive -> Active
    // Persisted in $XDG_RUNTIME_DIR/kamimusubi/caffeine-mode (survives shell restarts; auto-resets on reboot/poweroff)
    property string caffeineMode: "inactive" // "inactive" | "active" | "remote"
    property bool _caffeineInitialized: false
    property string _queuedCaffeineMode: ""
    readonly property bool caffeineActive: caffeineMode !== "inactive"
    readonly property string caffeineLabel: {
        if (caffeineMode === "active") return "Active";
        if (caffeineMode === "remote") return "Remote";
        return "Inactive";
    }
    readonly property string caffeineIcon: {
        if (caffeineMode === "active") return "coffee";
        if (caffeineMode === "remote") return "server";
        return "moon";
    }
    readonly property string caffeineDescription: {
        if (caffeineMode === "active") return "Keep display awake · no auto-sleep";
        if (caffeineMode === "remote") return "Allow display off · no auto-sleep";
        return "Default display & sleep behavior";
    }

    function setCaffeineMode(mode) {
        if (mode !== "active" && mode !== "remote" && mode !== "inactive")
            return;
        caffeineMode = mode;
        if (!standaloneModal)
            _applyCaffeineMode(mode);
    }

    function cycleCaffeineMode() {
        if (caffeineMode === "inactive")
            setCaffeineMode("active");
        else if (caffeineMode === "active")
            setCaffeineMode("remote");
        else
            setCaffeineMode("inactive");
        showCaffeineOsd();
    }

    function _applyCaffeineMode(mode) {
        if (caffeineApplyProc.running) {
            _queuedCaffeineMode = mode;
            return;
        }
        _queuedCaffeineMode = "";
        caffeineApplyProc.command = [
            "bash", "-c",
            "mode=\"$1\"; path=\"$2\"; mkdir -p \"$(dirname \"$path\")\"; " +
            "tmp=\"$path.tmp.$$\"; printf '%s\\n' \"$mode\" > \"$tmp\" && mv -f \"$tmp\" \"$path\"; " +
            "if [ \"$mode\" = 'active' ]; then " +
            "  systemctl --user stop hypridle.service 2>/dev/null || true; " +
            "else " +
            "  systemctl --user start hypridle.service 2>/dev/null || true; " +
            "fi",
            "--", mode, Config.caffeineStatePath
        ];
        caffeineApplyProc.running = true;
    }

    Process {
        id: caffeineInitProc
        running: false
        command: [
            "bash", "-c",
            "path=\"$1\"; " +
            "if [ -s \"$path\" ]; then " +
            "  tr -d '[:space:]' < \"$path\"; " +
            "elif systemctl --user is-active --quiet hypridle.service 2>/dev/null; then " +
            "  printf 'inactive'; " +
            "else " +
            "  printf 'active'; " +
            "fi",
            "--", Config.caffeineStatePath
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const val = this.text.trim();
                if (val === "active" || val === "remote" || val === "inactive")
                    root.caffeineMode = val;
                root._caffeineInitialized = true;
            }
        }
    }

    Process {
        id: caffeineApplyProc
        running: false
        onExited: {
            if (root._queuedCaffeineMode.length > 0) {
                const next = root._queuedCaffeineMode;
                root._queuedCaffeineMode = "";
                root._applyCaffeineMode(next);
            }
        }
    }

    Timer {
        id: caffeineBootSync
        interval: 50
        running: true
        repeat: false
        onTriggered: {
            if (!root.standaloneModal && !root._caffeineInitialized)
                caffeineInitProc.running = true;
        }
    }

    // Selected MPRIS player identity (Penpot 23 / 38)
    property string selectedMediaPlayer: ""

    // Shared single bar tooltip state (Penpot 31 / 33: 350ms delay, kept while hovering tooltip)
    property bool tooltipVisible: false
    property bool tooltipHovered: false
    property string tooltipIcon: ""
    property string tooltipTitle: ""
    property string tooltipBody: ""
    property string tooltipFooter: ""
    property real tooltipAnchorY: 0
    property string tooltipScreenName: ""

    property var _pendingTooltip: null
    property var _tooltipOwner: null

    function requestTooltip(screenName, anchorY, title, body, footer, owner, icon) {
        if (activePanel.length > 0 || (!title && !body))
            return;
        hideTooltipTimer.stop();
        _tooltipOwner = owner || null;
        _pendingTooltip = {
            screenName: screenName || "",
            anchorY: anchorY,
            icon: icon || "",
            title: title || "",
            body: body || "",
            footer: footer || ""
        };
        if (tooltipVisible) {
            _commitPendingTooltip();
        } else {
            showTooltipTimer.restart();
        }
    }

    function updateTooltip(owner, screenName, anchorY, title, body, footer, icon) {
        if (!owner || _tooltipOwner !== owner || activePanel.length > 0)
            return;
        _pendingTooltip = {
            screenName: screenName || "",
            anchorY: anchorY,
            icon: icon || "",
            title: title || "",
            body: body || "",
            footer: footer || ""
        };
        if (tooltipVisible)
            _commitPendingTooltip();
    }

    function cancelTooltip(owner) {
        if (owner && _tooltipOwner && owner !== _tooltipOwner)
            return;
        showTooltipTimer.stop();
        _pendingTooltip = null;
        if (tooltipVisible)
            hideTooltipTimer.restart();
        else
            _tooltipOwner = null;
    }

    function hideTooltip() {
        showTooltipTimer.stop();
        hideTooltipTimer.stop();
        _pendingTooltip = null;
        _tooltipOwner = null;
        tooltipVisible = false;
        tooltipHovered = false;
    }

    function _commitPendingTooltip() {
        if (!_pendingTooltip)
            return;
        tooltipScreenName = _pendingTooltip.screenName;
        tooltipAnchorY = _pendingTooltip.anchorY;
        tooltipIcon = _pendingTooltip.icon || "";
        tooltipTitle = _pendingTooltip.title;
        tooltipBody = _pendingTooltip.body;
        tooltipFooter = _pendingTooltip.footer;
        tooltipVisible = true;
    }

    Timer {
        id: showTooltipTimer
        interval: Config.tooltipDelayMs
        repeat: false
        onTriggered: root._commitPendingTooltip()
    }

    Timer {
        id: hideTooltipTimer
        interval: 140
        repeat: false
        onTriggered: {
            if (!root.tooltipHovered) {
                root.tooltipVisible = false;
                root._tooltipOwner = null;
            }
        }
    }

    // OSD transient popup state
    property bool osdVisible: false
    property bool osdShowBar: true
    property bool osdAccent: false
    property string osdIcon: "volume-2"
    property string osdLabel: ""
    property real osdValue: 0.0
    property string osdText: ""

    function showOsd(icon, label, value, text, showBar, accented) {
        osdIcon = icon;
        osdLabel = label;
        osdValue = Math.max(0, Math.min(1, value));
        osdText = text;
        osdShowBar = (showBar === undefined) ? true : !!showBar;
        osdAccent = !!accented;
        osdVisible = true;
        osdTimer.restart();
    }

    function showVolumeOsd(vol, muted) {
        const v = Math.max(0, isNaN(vol) ? 0 : vol);
        const pct = Math.round(v * 100);
        const icon = (muted || pct === 0) ? "volume-x" : (pct < 40 ? "volume-1" : "volume-2");
        showOsd(icon, "Volume", muted ? 0 : Math.min(1, v), muted ? "Mute" : (pct + "%"));
    }

    function showMicOsd(vol, muted) {
        const v = Math.max(0, isNaN(vol) ? 0 : vol);
        const pct = Math.round(v * 100);
        showOsd((muted || pct === 0) ? "mic-off" : "mic", "Microphone", muted ? 0 : Math.min(1, v), muted ? "Mute" : (pct + "%"));
    }

    function showBrightnessOsd(pct) {
        const p = Math.max(0, Math.min(100, Math.round(pct)));
        showOsd("sun", "Brightness", p / 100.0, p + "%");
    }

    function showCaffeineOsd() {
        showOsd(caffeineIcon, "Caffeine", 0, caffeineLabel, false, caffeineActive);
    }

    function showPowerProfileOsd(iconName, label, accented) {
        showOsd(iconName || "gauge", "Power Profile", 0, label, false, accented);
    }

    Timer {
        id: osdTimer
        interval: 1600
        repeat: false
        onTriggered: root.osdVisible = false
    }

    function togglePanel(name, screenName) {
        if (locked)
            return;
        hideTooltip();
        const targetScreen = _resolveScreenName(screenName);

        // Resident shell delegates heavy modals (launcher / clipboard / wallpaper) to isolated one-shot qs processes
        if (!standaloneModal && isIsolatedModal(name)) {
            if (activePanel === name && modalProc.running && (!screenName || panelScreenName === targetScreen)) {
                closePanels();
                return;
            }
            controlCenterSubpage = "home";
            trayOpenFcitxMenu = false;
            panelScreenName = targetScreen;
            activePanel = name;
            if (modalProc.running) {
                _pendingModal = { name: name, screen: targetScreen };
                modalProc.running = false;
            } else {
                _launchModal(name, targetScreen);
            }
            return;
        }

        if (!standaloneModal)
            _stopModal();

        if (name === "power") {
            if (activePanel === "control-center" && controlCenterSubpage === "power") {
                closePanels();
            } else {
                panelScreenName = targetScreen;
                controlCenterSubpage = "power";
                activePanel = "control-center";
            }
            return;
        }
        if (activePanel === name && (!screenName || panelScreenName === targetScreen)) {
            if (name === "tray" && trayOpenFcitxMenu) {
                trayOpenFcitxMenu = false;
                return;
            }
            closePanels();
            return;
        }
        panelScreenName = targetScreen;
        if (name === "control-center")
            controlCenterSubpage = "home";
        if (name === "tray")
            trayOpenFcitxMenu = false;
        activePanel = name;
    }

    function openControlCenterSubpage(subpage, screenName) {
        hideTooltip();
        if (!standaloneModal)
            _stopModal();
        const targetScreen = _resolveScreenName(screenName);
        if (activePanel === "control-center" && controlCenterSubpage === subpage && (!screenName || panelScreenName === targetScreen)) {
            closePanels();
            return;
        }
        trayOpenFcitxMenu = false;
        panelScreenName = targetScreen;
        controlCenterSubpage = subpage || "home";
        activePanel = "control-center";
    }

    function openTrayFcitxMenu(screenName) {
        hideTooltip();
        if (!standaloneModal)
            _stopModal();
        const targetScreen = _resolveScreenName(screenName);
        if (activePanel === "tray" && trayOpenFcitxMenu && (!screenName || panelScreenName === targetScreen)) {
            closePanels();
        } else {
            panelScreenName = targetScreen;
            trayOpenFcitxMenu = true;
            activePanel = "tray";
        }
    }

    function closePanels() {
        hideTooltip();
        if (!standaloneModal)
            _stopModal();
        activePanel = "";
        controlCenterSubpage = "home";
        trayOpenFcitxMenu = false;
        panelScreenName = "";
    }

    function isPanelOpen(name) {
        return activePanel === name;
    }

    function shouldShowBarOn(screenName) {
        if (!screenName)
            return false;
        if (screenName === Config.remoteOutputName)
            return remoteActive;
        return true;
    }
}
