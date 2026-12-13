import QtQuick
import "../../core"

Text {
    visible: Config.saveFailed
    text: "Settings not saved · Retry"
    font.family: Theme.fontUi
    font.pixelSize: 13
    font.weight: Font.Medium
    color: Theme.danger

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: Config.retrySave()
    }
}
