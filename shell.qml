pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import "core"
import "services"
import "modules/bar"
import "modules/controlcenter"
import "modules/notifications"
import "modules/osd"

ShellRoot {
    id: root

    function screenByName(name) {
        const screens = Quickshell.screens;
        if (name && screens) {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i].name === name)
                    return screens[i];
            }
        }
        return screens && screens.length > 0 ? screens[0] : null;
    }

    function focusedMonitorName() {
        return Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
    }

    // Locked to the monitor where each overlay/alert opened (never follows cursor across monitors)
    readonly property var lockedPanelScreen: screenByName(ShellState.panelScreenName)
    readonly property var tooltipScreen: screenByName(ShellState.tooltipScreenName || focusedMonitorName())

    readonly property bool hasActivePopups: NotificationService.hasActivePopups
    property bool keepBannersAlive: false
    property string bannerScreenName: ""
    readonly property var lockedBannerScreen: screenByName(bannerScreenName)

    onHasActivePopupsChanged: {
        if (hasActivePopups) {
            if (!keepBannersAlive || bannerScreenName.length === 0)
                bannerScreenName = focusedMonitorName();
            bannerLingerTimer.stop();
            keepBannersAlive = true;
        } else {
            bannerLingerTimer.restart();
        }
    }

    Timer {
        id: bannerLingerTimer
        interval: 260
        repeat: false
        onTriggered: {
            root.keepBannersAlive = false;
            root.bannerScreenName = "";
        }
    }

    property bool keepOsdAlive: false
    property string osdScreenName: ""
    readonly property var lockedOsdScreen: screenByName(osdScreenName)

    Connections {
        target: ShellState
        function onOsdVisibleChanged() {
            if (ShellState.osdVisible) {
                if (!root.keepOsdAlive || root.osdScreenName.length === 0)
                    root.osdScreenName = root.focusedMonitorName();
                osdLingerTimer.stop();
                root.keepOsdAlive = true;
            } else {
                osdLingerTimer.restart();
            }
        }
    }

    Timer {
        id: osdLingerTimer
        interval: 220
        repeat: false
        onTriggered: {
            root.keepOsdAlive = false;
            root.osdScreenName = "";
        }
    }

    Component.onCompleted: {
        if (hasActivePopups) {
            bannerScreenName = focusedMonitorName();
            keepBannersAlive = true;
        }
    }

    Ipc {}

    // Resident wallpaper auto-random timer (controlled via WallpaperSelector / config.json; paused during Game Mode)
    Timer {
        id: wallpaperAutoTimer
        interval: Math.max(60000, Config.wallpaperIntervalMinutes * 60 * 1000)
        running: Config.wallpaperAutoRandom && !ShellState.wallpaperAutoPaused
        repeat: true
        onTriggered: Quickshell.execDetached([Config.themeSwitcherCmd, "random"])
    }

    // Per-monitor Left Sidebar (RMT-1 gated by ShellState.remoteActive)
    Variants {
        model: Quickshell.screens

        delegate: LazyLoader {
            id: barLoader
            required property var modelData
            active: ShellState.shouldShowBarOn(modelData.name)

            component: Bar {
                screen: barLoader.modelData
            }
        }
    }

    // Debounced GC after transient overlays unload so JS/QML wrappers are reclaimed
    // and jemalloc can decay freed pages back to the OS promptly.
    Timer {
        id: overlayGcTimer
        interval: 400
        repeat: false
        onTriggered: gc()
    }

    function scheduleOverlayGc() {
        overlayGcTimer.restart();
    }

    // Bar Hover Tooltip (Penpot 31 / 33: 350ms delay, suppressed while any panel is open)
    LazyLoader {
        active: ShellState.tooltipVisible && ShellState.activePanel.length === 0 && !!root.tooltipScreen
        onActiveChanged: if (!active)
            root.scheduleOverlayGc()
        component: BarTooltip {
            screen: root.tooltipScreen
        }
    }

    // System Tray Popover (locked to opened monitor)
    LazyLoader {
        active: ShellState.isPanelOpen("tray") && !!root.lockedPanelScreen
        onActiveChanged: if (!active)
            root.scheduleOverlayGc()
        component: TrayPopover {
            screen: root.lockedPanelScreen
        }
    }

    // Dynamic Overlays (locked to opened monitor, closed on outside click via HyprlandFocusGrab)
    LazyLoader {
        active: ShellState.isPanelOpen("control-center") && !!root.lockedPanelScreen
        onActiveChanged: if (!active)
            root.scheduleOverlayGc()
        component: ControlCenter {
            screen: root.lockedPanelScreen
        }
    }

    LazyLoader {
        active: ShellState.isPanelOpen("notifications") && !!root.lockedPanelScreen
        onActiveChanged: if (!active)
            root.scheduleOverlayGc()
        component: NotificationCenter {
            screen: root.lockedPanelScreen
        }
    }

    // Transient alerts lock to the focused monitor at arrival (lingers on exit so animations complete cleanly)
    LazyLoader {
        active: (root.hasActivePopups || root.keepBannersAlive) && !ShellState.isPanelOpen("notifications") && !ShellState.locked && !!root.lockedBannerScreen
        onActiveChanged: if (!active)
            root.scheduleOverlayGc()
        component: NotificationBanners {
            screen: root.lockedBannerScreen
        }
    }

    LazyLoader {
        active: (ShellState.osdVisible || root.keepOsdAlive) && !ShellState.locked && !!root.lockedOsdScreen
        onActiveChanged: if (!active)
            root.scheduleOverlayGc()
        component: Osd {
            screen: root.lockedOsdScreen
        }
    }
}
