import QtQuick
import "../../core"

Rectangle {
    id: root

    property string iconName: "x"
    property int iconSize: 18
    property color iconColor: Theme.fg
    property color baseColor: Theme.bgElevated
    property bool active: false

    signal clicked

    width: 36
    height: 36
    radius: 10
    color: active ? Theme.activeSurface : (ma.containsMouse ? Theme.hoverSurface : baseColor)

    Behavior on color {
        ColorAnimation {
            duration: 120
        }
    }

    LucideIcon {
        anchors.centerIn: parent
        name: root.iconName
        size: root.iconSize
        color: root.iconColor
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
