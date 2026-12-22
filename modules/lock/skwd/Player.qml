import QtQuick
import Kamimusubi.Skwd 1.0

// Loaded by LockWallpaper only for motion sources. The loader supplies the
// monitor and assignment. Never apply or pause a desktop wallpaper here.
SkwdVideoItem {
    paper: "skwd-paper-v2"
    output: outputName
    assignment: streamAssignment
    paused: pausePlayback
    streamWidth: Math.round(width * Screen.devicePixelRatio)
    streamHeight: Math.round(height * Screen.devicePixelRatio)
    streamFps: 30
}
