pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import "core"
import "services"
import "modules/clipboard"

// Standalone one-shot process for ClipboardPanel (exits on close to return all RAM/VRAM to OS)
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
    readonly property bool readyToQuit: !ShellState.isPanelOpen("clipboard") && !ClipboardService.busy

    onReadyToQuitChanged: {
        if (readyToQuit)
            quitTimer.restart();
        else
            quitTimer.stop();
    }

    Component.onCompleted: {
        ShellState.standaloneModal = true;
        ShellState.panelScreenName = targetScreen ? targetScreen.name : "";
        ShellState.activePanel = "clipboard";
    }

    Timer {
        id: quitTimer
        interval: 80
        repeat: false
        onTriggered: {
            if (root.readyToQuit)
                Qt.quit();
        }
    }

    LazyLoader {
        active: ShellState.isPanelOpen("clipboard") && !!root.targetScreen
        component: ClipboardPanel {
            screen: root.targetScreen
        }
    }
}
