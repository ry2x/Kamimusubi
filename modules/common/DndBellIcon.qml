import QtQuick
import "../../core"

// Animated bell / bell-off icon for Do Not Disturb toggles (zero idle CPU).
Item {
    id: root

    property bool muted: false
    property int size: 16
    property color color: Theme.fg
    property bool _ready: false

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    Component.onCompleted: _ready = true

    onMutedChanged: {
        if (!_ready)
            return;
        muteAnim.stop();
        ringAnim.stop();
        bellIcon.rotation = 0;
        bellIcon.scale = 1.0;
        if (muted)
            muteAnim.start();
        else
            ringAnim.start();
    }

    LucideIcon {
        id: bellIcon
        anchors.centerIn: parent
        transformOrigin: Item.Top
        name: root.muted ? "bell-off" : "bell"
        size: root.size
        color: root.color
    }

    // Crisp pop + mute-shake when DND turns ON
    ParallelAnimation {
        id: muteAnim

        SequentialAnimation {
            NumberAnimation {
                target: bellIcon
                property: "scale"
                from: 0.72
                to: 1.15
                duration: 130
                easing.type: Easing.OutBack
            }
            NumberAnimation {
                target: bellIcon
                property: "scale"
                to: 1.0
                duration: 110
                easing.type: Easing.OutCubic
            }
        }

        SequentialAnimation {
            NumberAnimation {
                target: bellIcon
                property: "rotation"
                to: -16
                duration: 65
                easing.type: Easing.OutQuad
            }
            NumberAnimation {
                target: bellIcon
                property: "rotation"
                to: 12
                duration: 75
                easing.type: Easing.InOutQuad
            }
            NumberAnimation {
                target: bellIcon
                property: "rotation"
                to: -6
                duration: 65
                easing.type: Easing.InOutQuad
            }
            NumberAnimation {
                target: bellIcon
                property: "rotation"
                to: 0
                duration: 75
                easing.type: Easing.OutCubic
            }
        }
    }

    // Playful top-pivot ringing swing + pop when DND turns OFF
    ParallelAnimation {
        id: ringAnim

        SequentialAnimation {
            NumberAnimation {
                target: bellIcon
                property: "scale"
                from: 0.84
                to: 1.12
                duration: 120
                easing.type: Easing.OutBack
            }
            NumberAnimation {
                target: bellIcon
                property: "scale"
                to: 1.0
                duration: 130
                easing.type: Easing.OutCubic
            }
        }

        SequentialAnimation {
            NumberAnimation {
                target: bellIcon
                property: "rotation"
                to: -24
                duration: 70
                easing.type: Easing.OutQuad
            }
            NumberAnimation {
                target: bellIcon
                property: "rotation"
                to: 20
                duration: 90
                easing.type: Easing.InOutQuad
            }
            NumberAnimation {
                target: bellIcon
                property: "rotation"
                to: -14
                duration: 85
                easing.type: Easing.InOutQuad
            }
            NumberAnimation {
                target: bellIcon
                property: "rotation"
                to: 8
                duration: 75
                easing.type: Easing.InOutQuad
            }
            NumberAnimation {
                target: bellIcon
                property: "rotation"
                to: -4
                duration: 65
                easing.type: Easing.InOutQuad
            }
            NumberAnimation {
                target: bellIcon
                property: "rotation"
                to: 0
                duration: 65
                easing.type: Easing.OutCubic
            }
        }
    }
}
