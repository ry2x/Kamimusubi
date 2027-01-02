pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../../core"
import "../common"

// Penpot 35 / Tray Dark — Custom Styled DBusMenu Card (248px wide, r=12, 28px entries, 8x8 radio dot)
Rectangle {
    id: root

    property string title: ""
    property var entries: []
    property var activeSubmenuEntry: null

    signal entryTriggered(var entry)
    signal submenuRequested(var entry)

    readonly property int contentTotalHeight: {
        let h = 0;
        for (let i = 0; i < entries.length; i++)
            h += entries[i].isSeparator ? 9 : 28;
        return Math.max(28, h);
    }

    width: 248
    implicitHeight: Math.min(440, headerItem.height + contentTotalHeight + 18)
    radius: 12
    color: Theme.withAlpha(Theme.bgCard, Theme.panelOpacity)
    border.width: 0
    clip: true

    // Menu title (12px semibold fgMuted)
    Item {
        id: headerItem
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 6
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        height: root.title.length > 0 ? 28 : 4

        Text {
            visible: root.title.length > 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.title
            elide: Text.ElideRight
            font.family: Theme.fontJp
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: Theme.fgMuted
        }
    }

    Flickable {
        id: listFlick
        anchors.top: headerItem.bottom
        anchors.topMargin: 4
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8
        contentWidth: width
        contentHeight: entryCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: entryCol
            width: parent.width
            spacing: 0

            Repeater {
                model: root.entries

                delegate: Item {
                    id: slot
                    required property var modelData

                    width: entryCol.width
                    height: modelData.isSeparator ? 9 : 28

                    // 1px Separator (Penpot 35: 224x1 #414d60)
                    Rectangle {
                        visible: slot.modelData.isSeparator
                        anchors.centerIn: parent
                        width: parent.width - 24
                        height: 1
                        color: Theme.border
                    }

                    // Menu entry row (232x28, r=5)
                    Rectangle {
                        visible: !slot.modelData.isSeparator
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        radius: 5
                        opacity: slot.modelData.enabled ? 1.0 : 0.45
                        color: {
                            if (!slot.modelData.enabled)
                                return "transparent";
                            if (entryMa.pressed && entryMa.containsMouse)
                                return Theme.pressedSurface;
                            if (root.activeSubmenuEntry === slot.modelData)
                                return Theme.hoverSurface;
                            if (entryMa.containsMouse)
                                return Theme.hoverSurface;
                            return "transparent";
                        }

                        // Radio checked dot (8x8 accent circle)
                        Rectangle {
                            visible: slot.modelData.buttonType === QsMenuButtonType.RadioButton && slot.modelData.checkState === Qt.Checked
                            width: 8
                            height: 8
                            radius: 4
                            color: Theme.accent
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        // Checkbox checked tick
                        LucideIcon {
                            visible: slot.modelData.buttonType === QsMenuButtonType.CheckBox && slot.modelData.checkState === Qt.Checked
                            name: "check"
                            size: 13
                            color: Theme.accent
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        // Entry label (x=24, 12px regular)
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 24
                            anchors.right: chevronIcon.visible ? chevronIcon.left : parent.right
                            anchors.rightMargin: chevronIcon.visible ? 6 : 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: (slot.modelData.text || "").replace(/&([^&])/g, "$1")
                            elide: Text.ElideRight
                            font.family: Theme.fontJp
                            font.pixelSize: 12
                            font.weight: Font.Normal
                            color: Theme.fg
                        }

                        // Submenu chevron (14x14)
                        LucideIcon {
                            id: chevronIcon
                            visible: slot.modelData.hasChildren
                            name: "chevron-right"
                            size: 14
                            color: Theme.fgMuted
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        MouseArea {
                            id: entryMa
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: slot.modelData.enabled
                            cursorShape: Qt.PointingHandCursor

                            onEntered: {
                                if (slot.modelData.hasChildren)
                                    root.submenuRequested(slot.modelData);
                                else if (root.activeSubmenuEntry !== null)
                                    root.submenuRequested(null);
                            }

                            onClicked: {
                                if (slot.modelData.hasChildren) {
                                    root.submenuRequested(slot.modelData);
                                } else {
                                    slot.modelData.triggered();
                                    root.entryTriggered(slot.modelData);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
