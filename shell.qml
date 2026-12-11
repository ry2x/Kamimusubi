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

    // Tracks focused monitor (used for transient alerts: Banners & OSD)
    readonly property var activeScreen: screenByName(Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "")

    // Locked to the monitor where the panel was opened (does not follow mouse/focus to other monitors)
    readonly property var lockedPanelScreen: screenByName(ShellState.panelScreenName)

    readonly property var tooltipScreen: screenByName(ShellState.tooltipScreenName || (Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""))

    readonly property bool hasActivePopups: NotificationService.items.some(it => it.popupVisible)
    property bool keepBannersAlive: false

    onHasActivePopupsChanged: {
        if (hasActivePopups) {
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
        onTriggered: root.keepBannersAlive = false
    }

    property bool keepOsdAlive: false

    Connections {
        target: ShellState
        function onOsdVisibleChanged() {
            if (ShellState.osdVisible) {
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
        onTriggered: root.keepOsdAlive = false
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
            required property var modelData
            active: ShellState.shouldShowBarOn(modelData.name)

            component: Bar {
                screen: modelData
            }
        }
    }

    // Bar Hover Tooltip (Penpot 31 / 33: 350ms delay, suppressed while any panel is open)
    LazyLoader {
        active: ShellState.tooltipVisible && ShellState.activePanel.length === 0 && !!root.tooltipScreen
        component: BarTooltip {
            screen: root.tooltipScreen
        }
    }

    // System Tray Popover (locked to opened monitor)
    LazyLoader {
        active: ShellState.isPanelOpen("tray") && !!root.lockedPanelScreen
        component: TrayPopover {
            screen: root.lockedPanelScreen
        }
    }

    // Dynamic Overlays (locked to opened monitor, closed on outside click via HyprlandFocusGrab)
    LazyLoader {
        active: ShellState.isPanelOpen("control-center") && !!root.lockedPanelScreen
        component: ControlCenter {
            screen: root.lockedPanelScreen
        }
    }

    LazyLoader {
        active: ShellState.isPanelOpen("notifications") && !!root.lockedPanelScreen
        component: NotificationCenter {
            screen: root.lockedPanelScreen
        }
    }

    // Transient alerts follow active monitor (lingers 260ms on last exit so slide-out animation completes)
    LazyLoader {
        active: (root.hasActivePopups || root.keepBannersAlive) && !ShellState.isPanelOpen("notifications") && !!root.activeScreen
        component: NotificationBanners {
            screen: root.activeScreen
        }
    }

    LazyLoader {
        active: (ShellState.osdVisible || root.keepOsdAlive) && !!root.activeScreen
        component: Osd {
            screen: root.activeScreen
        }
    }
}
