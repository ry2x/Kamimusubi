import QtQuick
import Quickshell
import "core"
import "modules/lock"

// Standalone one-shot process for LockScreen (Penpot 11 / QS Dark).
// Exits immediately on unlock so full-screen wallpaper textures and GPU allocations return to the OS.
ShellRoot {
    id: root

    property bool _hasLockedOnce: false

    Component.onCompleted: {
        ShellState.standaloneModal = true;
        ShellState.locked = true;
        _hasLockedOnce = true;
    }

    Connections {
        target: ShellState
        function onLockedChanged() {
            if (root._hasLockedOnce && !ShellState.locked)
                quitTimer.restart();
        }
    }

    Timer {
        id: quitTimer
        interval: 60
        repeat: false
        onTriggered: {
            if (!ShellState.locked)
                Qt.quit();
        }
    }

    LockScreen {}
}
