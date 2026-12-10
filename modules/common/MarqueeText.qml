import QtQuick
import QtQuick.Window
import "../../core"

// Smooth horizontal marquee that stays completely static (0 CPU) when text fits or window is hidden.
Item {
    id: root

    property string text: ""
    property color color: Theme.fg
    property alias font: primaryText.font
    property int gap: 36
    property real speed: 34 // pixels per second
    property int pauseMs: 1800
    property bool active: true

    readonly property bool windowVisible: Window.window ? Window.window.visible : true
    readonly property bool overflows: root.width > 0 && primaryText.implicitWidth > root.width + 1
    readonly property bool shouldScroll: root.active && root.visible && root.windowVisible && overflows
    readonly property real travelDistance: primaryText.implicitWidth + root.gap
    readonly property int scrollDuration: Math.max(1800, Math.round((travelDistance / Math.max(10, root.speed)) * 1000))

    property real scrollX: 0

    implicitWidth: primaryText.implicitWidth
    implicitHeight: primaryText.implicitHeight
    clip: true

    function _syncAnimation() {
        marqueeAnim.stop();
        root.scrollX = 0;
        if (root.shouldScroll)
            marqueeAnim.start();
    }

    onTextChanged: _syncAnimation()
    onWidthChanged: _syncAnimation()
    onShouldScrollChanged: _syncAnimation()

    SequentialAnimation {
        id: marqueeAnim
        loops: Animation.Infinite
        running: false

        PauseAnimation {
            duration: root.pauseMs
        }

        NumberAnimation {
            target: root
            property: "scrollX"
            from: 0
            to: -root.travelDistance
            duration: root.scrollDuration
            easing.type: Easing.Linear
        }

        PropertyAction {
            target: root
            property: "scrollX"
            value: 0
        }
    }

    Text {
        id: primaryText
        x: root.scrollX
        anchors.verticalCenter: parent.verticalCenter
        text: root.text
        color: root.color
        textFormat: Text.PlainText
        onImplicitWidthChanged: root._syncAnimation()
    }

    Text {
        visible: root.overflows
        x: root.scrollX + root.travelDistance
        anchors.verticalCenter: parent.verticalCenter
        text: root.text
        color: root.color
        font: primaryText.font
        textFormat: Text.PlainText
    }
}
