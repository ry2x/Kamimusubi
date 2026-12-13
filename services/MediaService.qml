pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "../core"

Singleton {
    id: root

    readonly property var players: Mpris.players.values
    readonly property var player: resolvePlayer(players)
    property string _selectedName: ""

    // The lock screen runs in a separate process. Only share the service name,
    // which distinguishes instances even when they have the same display name.
    FileView {
        id: selection
        path: Quickshell.env("XDG_RUNTIME_DIR") ? Config.runtimeDir + "/media-player" : ""
        printErrors: false
        blockWrites: true
        atomicWrites: true
        watchChanges: true
        onLoaded: root._selectedName = text().trim()
        onLoadFailed: root._selectedName = ""
        onFileChanged: reload()
    }

    function select(source) {
        _selectedName = source ? source.dbusName : "";
        if (selection.path)
            selection.setText(_selectedName);
    }

    function resolvePlayer(available) {
        if (!available || !available.length)
            return null;
        const selected = _selectedName && available.find(p => p && p.dbusName === _selectedName);
        return selected || available.find(p => p && p.isPlaying) || available[0];
    }
}
