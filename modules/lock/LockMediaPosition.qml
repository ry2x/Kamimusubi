import QtQuick

Item {
    id: root

    required property var player
    required property bool active
    property real position: 0

    function sync() {
        const seconds = player ? player.position : 0;
        position = Number.isFinite(seconds) && seconds >= 0 ? seconds : 0;
    }

    onPlayerChanged: sync()
    onActiveChanged: sync()

    // A paused player can still seek or change tracks via another client.
    Connections {
        target: root.player
        function onPositionChanged() {
            root.sync();
        }
        function onPostTrackChanged() {
            root.sync();
        }
        function onIsPlayingChanged() {
            root.sync();
        }
    }

    // MPRIS does not send periodic updates during uninterrupted playback.
    Timer {
        interval: 1000
        running: root.active && !!root.player && root.player.isPlaying
        repeat: true
        onTriggered: root.sync()
    }
}
