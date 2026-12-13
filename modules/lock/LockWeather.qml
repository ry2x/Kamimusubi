import QtQuick
import Quickshell.Io
import "../../core"

// The lock process only reads the resident shell's snapshot, even when offline.
FileView {
    id: root

    path: Config.weatherLockStatePath
    watchChanges: true
    printErrors: false

    property var snapshot: null
    property double nowMs: Date.now()
    readonly property bool available: !!snapshot && snapshot.available === true
        && snapshot.locationKey === Config.weatherLocationKey
        && Number.isFinite(snapshot.updatedMs) && snapshot.updatedMs > 0
        && snapshot.updatedMs <= nowMs && nowMs - snapshot.updatedMs < Config.weatherStaleMs
        && typeof snapshot.tempText === "string" && snapshot.tempText.trim().length > 0
        && typeof snapshot.iconName === "string" && snapshot.iconName.length > 0
    readonly property string tempText: available ? snapshot.tempText : ""
    readonly property string iconName: available ? snapshot.iconName : "cloud"

    function refresh() {
        // An unchanged file can expire while the resident shell is stopped.
        nowMs = Date.now();
        reload();
    }

    onLoaded: {
        nowMs = Date.now();
        try {
            snapshot = JSON.parse(text());
        } catch (err) {
            snapshot = null;
        }
    }
    onLoadFailed: snapshot = null
    onFileChanged: refresh()
}
