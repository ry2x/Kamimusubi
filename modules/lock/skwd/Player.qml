import QtQuick
import Kamimusubi.Skwd 1.0

// Loaded by LockWallpaper only for motion sources. The loader supplies the
// monitor and assignment. Never apply or pause a desktop wallpaper here.
SkwdVideoItem {
    id: playerRoot
    readonly property var loader: playerRoot.parent

    paper: "skwd-paper-v2"
    output: playerRoot.loader?.outputName ?? ""
    assignment: playerRoot.loader?.streamAssignment ?? ""
    paused: Boolean(playerRoot.loader?.pausePlayback)
    streamWidth: Math.round(playerRoot.width * Screen.devicePixelRatio)
    streamHeight: Math.round(playerRoot.height * Screen.devicePixelRatio)
    streamFps: 30
}
