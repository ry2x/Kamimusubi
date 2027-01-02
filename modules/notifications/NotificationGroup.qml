pragma ComponentBehavior: Bound
import QtQuick
import "../../core"
import "../common"

// Same-app notification stack/accordion group (zero-overlap synchronous height + smooth unfold/fold)
Item {
    id: grp

    required property var group
    property bool expanded: false

    signal toggleExpand
    signal clearGroup
    signal openEntry(int id)
    signal dismissEntry(int id)
    signal invokeEntryAction(int id, string actId)

    readonly property var entries: group ? group.entries : []
    readonly property int count: entries.length
    readonly property bool isMulti: count >= 2
    readonly property bool isStacked: isMulti && !expanded
    readonly property var topEntry: count > 0 ? entries[0] : null
    readonly property real lipHeight: isStacked ? (count >= 3 ? 13 : 7) : 0
    readonly property var fallbackEntry: ({
            id: -1,
            appName: "",
            appIcon: "",
            summary: "",
            body: "",
            image: "",
            urgency: 0,
            actions: [],
            timestamp: 0,
            unread: false
        })

    readonly property real targetHeight: {
        if (!topEntry)
            return 0;
        if (!isMulti)
            return singleCard.implicitHeight;
        if (isStacked)
            return topCard.implicitHeight + lipHeight;
        return expandedCol.implicitHeight;
    }

    implicitHeight: targetHeight
    height: targetHeight
    clip: true

    Behavior on height {
        NumberAnimation {
            duration: 220
            easing.type: Easing.OutCubic
        }
    }

    // Case 1: Single notification
    NotificationCard {
        id: singleCard
        visible: !grp.isMulti && !!grp.topEntry
        width: grp.width
        entry: grp.topEntry || grp.fallbackEntry
        standalone: false
        clickable: true
        onOpenDetails: if (grp.topEntry)
            grp.openEntry(grp.topEntry.id)
        onDismissed: if (grp.topEntry)
            grp.dismissEntry(grp.topEntry.id)
        onActionTriggered: actId => {
            if (grp.topEntry)
                grp.invokeEntryAction(grp.topEntry.id, actId);
        }
    }

    // Case 2: Multi notification collapsed stack (front card + clean bottom depth lips)
    Item {
        visible: grp.isStacked && !!grp.topEntry
        width: grp.width
        height: topCard.implicitHeight + grp.lipHeight

        NotificationCard {
            id: topCard
            width: parent.width
            entry: grp.topEntry || grp.fallbackEntry
            standalone: false
            clickable: true
            stackExtraCount: Math.max(0, grp.count - 1)
            onOpenDetails: grp.toggleExpand()
            onDismissed: grp.clearGroup()
            onActionTriggered: actId => {
                if (grp.topEntry)
                    grp.invokeEntryAction(grp.topEntry.id, actId);
            }
        }

        // 2nd-layer lip strictly clipped below front card
        Item {
            x: 0
            y: topCard.implicitHeight
            width: parent.width
            height: 7
            clip: true

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: -14
                width: parent.width - 14
                height: 20
                radius: 12
                color: Theme.withAlpha(Theme.bgCard, 0.36)
                border.width: 1
                border.color: Theme.withAlpha(Theme.cardBorder, 0.78)
            }
        }

        // 3rd-layer lip strictly clipped below 2nd layer (>= 3 notifications)
        Item {
            visible: grp.count >= 3
            x: 0
            y: topCard.implicitHeight + 6
            width: parent.width
            height: 7
            clip: true

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: -14
                width: parent.width - 28
                height: 20
                radius: 12
                color: Theme.withAlpha(Theme.bgCard, 0.24)
                border.width: 1
                border.color: Theme.withAlpha(Theme.cardBorder, 0.52)
            }
        }
    }

    // Case 3: Multi notification expanded accordion
    Column {
        id: expandedCol
        visible: grp.isMulti && grp.expanded
        width: grp.width
        spacing: 8

        Item {
            width: parent.width
            height: 28

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: (grp.group ? grp.group.appName : "") + " · " + grp.count
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: Theme.fgMuted
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Rectangle {
                    height: 26
                    width: colLblRow.implicitWidth + 18
                    radius: 8
                    color: grpColMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
                    border.width: 1
                    border.color: Theme.cardBorder

                    Row {
                        id: colLblRow
                        anchors.centerIn: parent
                        spacing: 4

                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "chevron-down"
                            size: 12
                            color: Theme.accentSubtle
                            rotation: 180
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Collapse"
                            font.family: Theme.fontJp
                            font.pixelSize: 11
                            color: Theme.accentSubtle
                        }
                    }

                    MouseArea {
                        id: grpColMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: grp.toggleExpand()
                    }
                }

                Rectangle {
                    height: 26
                    width: 26
                    radius: 8
                    color: grpClrMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
                    border.width: 1
                    border.color: Theme.cardBorder

                    LucideIcon {
                        anchors.centerIn: parent
                        name: "x"
                        size: 13
                        color: Theme.fgMuted
                    }

                    MouseArea {
                        id: grpClrMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: grp.clearGroup()
                    }
                }
            }
        }

        Repeater {
            model: (grp.isMulti && grp.expanded) ? grp.entries : []

            delegate: NotificationCard {
                required property var modelData
                width: expandedCol.width
                entry: modelData
                standalone: false
                clickable: true
                onOpenDetails: grp.openEntry(modelData.id)
                onDismissed: grp.dismissEntry(modelData.id)
                onActionTriggered: actId => grp.invokeEntryAction(modelData.id, actId)
            }
        }
    }
}
