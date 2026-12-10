import QtQuick
import Quickshell
import Quickshell.Hyprland
import "core"
import "services"
import "modules/wallpaper"

// Standalone one-shot process for WallpaperSelector (keeps alive only while folder picker or apply pipeline runs, then exits)
ShellRoot {
    id: root

    function resolveScreen() {
        const wanted = Quickshell.env("KAMIMUSUBI_MONITOR")
            || (Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "");
        const screens = Quickshell.screens;
        if (wanted && screens) {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i].name === wanted)
                    return screens[i];
            }
        }
        return screens && screens.length > 0 ? screens[0] : null;
    }

    readonly property var targetScreen: resolveScreen()
    readonly property bool readyToQuit: !ShellState.isPanelOpen("wallpaper")
        && !WallpaperService.pickingFolder
        && !WallpaperService.applying
        && !Config.saving

    onReadyToQuitChanged: {
        if (readyToQuit)
            quitTimer.restart();
        else
            quitTimer.stop();
    }

    Component.onCompleted: {
        ShellState.standaloneModal = true;
        ShellState.panelScreenName = targetScreen ? targetScreen.name : "";
        ShellState.activePanel = "wallpaper";
    }

    Timer {
        id: quitTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (root.readyToQuit)
                Qt.quit();
        }
    }

    LazyLoader {
        active: ShellState.isPanelOpen("wallpaper") && !!root.targetScreen
        component: WallpaperSelector {
            screen: root.targetScreen
        }
    }
}
