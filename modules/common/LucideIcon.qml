import QtQuick
import "../../core"
import "LucidePaths.js" as LucidePaths

Image {
    id: root

    property string name: "circle"
    property int size: 18
    property color color: Theme.fg
    property real strokeWidth: 2

    width: size
    height: size
    sourceSize: Qt.size(size * 2, size * 2)
    cache: false
    smooth: true
    mipmap: false
    fillMode: Image.PreserveAspectFit
    source: LucidePaths.buildSvgDataUri(name, color, strokeWidth)
}
