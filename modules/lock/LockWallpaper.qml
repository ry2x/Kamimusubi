import QtQuick
import "../../core"

Item {
    id: root

    required property string monitor
    required property string poster
    required property var entry
    property bool paused: false
    readonly property bool frameReady: !!player.item && player.item.frameReady
    readonly property string motion: {
        if (!entry || !monitor || !["video", "we"].includes(entry.source.kind))
            return "";
        return JSON.stringify({
            outputs: [monitor],
            source: entry.source,
            fill_mode: entry.fill_mode || "fill",
            mute: true,
            volume: 0
        });
    }

    // Keep the player visible behind the poster so Qt renders the first frame.
    // A failed or unavailable plugin must never prevent LockSurface loading.
    Loader {
        id: player
        anchors.fill: parent
        asynchronous: true
        property string outputName: root.monitor
        property string streamAssignment: root.motion
        // A new output needs a first frame even when the seat is already idle.
        property bool pausePlayback: root.paused && root.frameReady
        property bool abandoned: false
        onStreamAssignmentChanged: abandoned = false
        active: streamAssignment.length > 0 && !abandoned
        source: "skwd/Player.qml"

        Timer {
            // Defer destruction until the native frame/error callback returns.
            interval: player.item?.failed ? 1 : 10000
            running: player.active && !root.frameReady
            onTriggered: player.abandoned = true
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: !root.frameReady && image.status !== Image.Ready
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0.0
                color: Theme.bgPanel
            }
            GradientStop {
                position: 0.55
                color: Theme.bgCard
            }
            GradientStop {
                position: 1.0
                color: Theme.bgControl
            }
        }
    }

    Image {
        id: image
        anchors.fill: parent
        source: root.entry?.source.kind === "static" ? "file://" + root.entry.source.path.split("/").map(seg => encodeURIComponent(seg)).join("/") : root.poster
        fillMode: Image.PreserveAspectCrop
        smooth: true
        cache: false
        asynchronous: true
        visible: !root.frameReady && status === Image.Ready
    }
}
