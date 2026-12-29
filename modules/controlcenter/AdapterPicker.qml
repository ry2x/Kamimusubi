pragma ComponentBehavior: Bound
import QtQuick
import "../../core"

Flow {
    id: root
    required property var labels
    required property int selectedIndex
    signal selected(int index)

    visible: labels.length > 1
    width: parent.width
    spacing: 6

    Repeater {
        model: root.labels
        delegate: Rectangle {
            id: optionItem
            required property int index
            required property string modelData
            width: Math.min(root.width, label.implicitWidth + 24)
            height: 32
            radius: 10
            color: index === root.selectedIndex ? Theme.activeSurface : Theme.cardSurface

            Text {
                id: label
                anchors.centerIn: parent
                width: parent.width - 20
                elide: Text.ElideRight
                text: optionItem.modelData
                font.family: Theme.fontUi
                font.pixelSize: 12
                color: Theme.fg
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.selected(optionItem.index)
            }
        }
    }
}
