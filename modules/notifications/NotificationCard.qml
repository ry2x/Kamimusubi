pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Notifications
import "../../core"
import "../../services"
import "../common"

// Penpot 07 / Notifications Card (81.44% standalone desktop banner / 42% NC history item / expanded detail mode)
Rectangle {
    id: root

    required property var entry
    property bool standalone: false
    property bool expanded: false
    property bool clickable: false
    property int stackExtraCount: 0

    signal dismissed()
    signal actionTriggered(string actionId)
    signal openDetails()
    signal hoverChanged(bool hovered)

    readonly property bool isCritical: root.entry.urgency === NotificationUrgency.Critical
    readonly property bool hasImage: !!(root.entry.image && root.entry.image.length > 0)
    readonly property bool isLongBody: !!(root.entry.body && root.entry.body.length > 96)
    readonly property bool canExpand: !expanded && (isLongBody || hasImage)

    readonly property string resolvedIconUrl: {
        const ic = root.entry.appIcon || "";
        if (!ic)
            return "";
        if (ic.startsWith("file://"))
            return ic;
        if (ic.startsWith("/"))
            return "file://" + ic;
        const p = Quickshell.iconPath(ic, true);
        return p || "";
    }

    radius: 14
    color: standalone ? Theme.standaloneSurface : Theme.cardSurface
    border.width: 1
    border.color: isCritical
        ? Theme.withAlpha(Theme.criticalFg, 0.65)
        : (standalone ? Theme.windowBorder : Theme.cardBorder)
    implicitHeight: cardCol.implicitHeight + 28

    // Hover tracker (pauses banner timeout on hover; click opens detail view in NC)
    MouseArea {
        id: cardHoverMa
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: root.clickable ? Qt.LeftButton : Qt.NoButton
        cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onContainsMouseChanged: root.hoverChanged(containsMouse)
        onClicked: {
            if (root.clickable)
                root.openDetails();
        }
    }

    // Unread accent dot (Penpot NC: 4x4 r=2)
    Rectangle {
        visible: !!root.entry.unread
        width: 4
        height: 4
        radius: 2
        color: root.isCritical ? Theme.criticalFg : Theme.accent
        anchors.left: parent.left
        anchors.leftMargin: 6
        anchors.top: parent.top
        anchors.topMargin: 28
    }

    Column {
        id: cardCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 14
        spacing: 10

        // Header row: icon + sender + relative time + close
        Item {
            width: parent.width
            height: 32

            Rectangle {
                id: iconBox
                width: 32
                height: 32
                radius: 9
                color: root.isCritical ? "#442e35" : Theme.accent

                Image {
                    id: appIconImg
                    visible: root.resolvedIconUrl.length > 0 && status === Image.Ready
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    source: root.resolvedIconUrl
                    sourceSize: Qt.size(40, 40)
                    cache: false
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    smooth: true
                }

                LucideIcon {
                    visible: appIconImg.status !== Image.Ready
                    anchors.centerIn: parent
                    name: root.isCritical ? "alert-circle" : "bell"
                    size: 16
                    color: root.isCritical ? Theme.criticalFg : Theme.fgOnAccent
                }
            }

            Row {
                anchors.left: iconBox.right
                anchors.leftMargin: 10
                anchors.right: timeLabel.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, parent.width - (stackPill.visible ? (stackPill.width + 6) : 0))
                    text: root.entry.appName || "Notification"
                    elide: Text.ElideRight
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: root.isCritical ? Theme.criticalFg : Theme.fgMuted
                }

                Rectangle {
                    id: stackPill
                    visible: root.stackExtraCount > 0
                    anchors.verticalCenter: parent.verticalCenter
                    height: 20
                    width: stackPillRow.implicitWidth + 12
                    radius: 6
                    color: Theme.activeSurface

                    Row {
                        id: stackPillRow
                        anchors.centerIn: parent
                        spacing: 3

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "+" + root.stackExtraCount + " more"
                            font.family: Theme.fontJp
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: Theme.accentSubtle
                        }

                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "chevron-down"
                            size: 10
                            color: Theme.accentSubtle
                        }
                    }
                }
            }

            Text {
                id: timeLabel
                anchors.right: closeBtn.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                text: NotificationService.relativeTime(root.entry.timestamp || Date.now())
                font.family: Theme.fontUi
                font.pixelSize: 11
                color: Theme.fgMuted
            }

            IconButton {
                id: closeBtn
                width: 32
                height: 32
                radius: 9
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                iconName: "x"
                iconSize: 15
                baseColor: "transparent"
                onClicked: root.dismissed()
            }
        }

        // Content row (compact thumbnail on right when collapsed; full-width image below when expanded)
        Item {
            width: parent.width
            implicitHeight: Math.max(textCol.implicitHeight, thumbBox.visible ? thumbBox.height : 0)

            Column {
                id: textCol
                anchors.left: parent.left
                anchors.right: thumbBox.visible ? thumbBox.left : parent.right
                anchors.rightMargin: thumbBox.visible ? 10 : 0
                spacing: 4

                Text {
                    width: parent.width
                    visible: text.length > 0
                    text: root.entry.summary || ""
                    wrapMode: Text.WordWrap
                    maximumLineCount: root.expanded ? 10 : 2
                    elide: root.expanded ? Text.ElideNone : Text.ElideRight
                    font.family: Theme.fontJp
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }

                Text {
                    width: parent.width
                    visible: text.length > 0
                    text: root.entry.body || ""
                    wrapMode: Text.WordWrap
                    maximumLineCount: root.expanded ? 50 : 3
                    elide: root.expanded ? Text.ElideNone : Text.ElideRight
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }
            }

            // Collapsed attachment thumbnail (Penpot: 96x56 r=8 with rounded MultiEffect mask)
            Rectangle {
                id: thumbBox
                visible: !root.expanded && root.hasImage && thumbImg.status !== Image.Error
                anchors.right: parent.right
                anchors.top: parent.top
                width: 96
                height: 56
                radius: 8
                color: "transparent"

                Rectangle {
                    id: thumbMask
                    anchors.fill: parent
                    radius: 8
                    visible: false
                    layer.enabled: true
                    layer.smooth: true
                }

                Item {
                    anchors.fill: parent
                    clip: true
                    layer.enabled: thumbImg.status === Image.Ready
                    layer.smooth: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: thumbMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0
                    }

                    Image {
                        id: thumbImg
                        anchors.fill: parent
                        source: root.entry.image || ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(192, 112)
                        cache: false
                        asynchronous: true
                        smooth: true
                    }
                }
            }
        }

        // Expanded large image preview (Penpot PROTO / details-screenshot)
        Rectangle {
            visible: root.expanded && root.hasImage
            width: parent.width
            height: 184
            radius: 10
            color: "transparent"

            Rectangle {
                id: bigImgMask
                anchors.fill: parent
                radius: 10
                visible: false
                layer.enabled: true
                layer.smooth: true
            }

            Item {
                anchors.fill: parent
                clip: true
                layer.enabled: bigImg.status === Image.Ready
                layer.smooth: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: bigImgMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }

                Image {
                    id: bigImg
                    anchors.fill: parent
                    source: root.expanded ? (root.entry.image || "") : ""
                    fillMode: Image.PreserveAspectFit
                    sourceSize: Qt.size(720, 420)
                    cache: false
                    asynchronous: true
                    smooth: true
                }
            }
        }

        // Actions row (+ "Read more" when long text / image attachment on collapsed card)
        Flow {
            visible: (root.entry.actions && root.entry.actions.length > 0) || (root.clickable && root.canExpand)
            width: parent.width
            spacing: 8

            Repeater {
                model: root.entry.actions || []

                delegate: Rectangle {
                    id: actionItem
                    required property var modelData
                    required property int index

                    height: 34
                    width: Math.max(76, actLabel.implicitWidth + 20)
                    radius: 10
                    color: index === 0
                        ? (actMa.containsMouse ? Theme.accent : Theme.activeSurface)
                        : (actMa.containsMouse ? Theme.hoverSurface : Theme.bgElevated)

                    Text {
                        id: actLabel
                        anchors.centerIn: parent
                        text: actionItem.modelData.text || actionItem.modelData.identifier
                        font.family: Theme.fontJp
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: actionItem.index === 0 ? Theme.accentSubtle : Theme.fgMuted
                    }

                    MouseArea {
                        id: actMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.actionTriggered(actionItem.modelData.identifier)
                    }
                }
            }

            Rectangle {
                visible: root.clickable && root.canExpand
                height: 34
                width: readMoreLbl.implicitWidth + 20
                radius: 10
                color: rmMa.containsMouse ? Theme.hoverSurface : Theme.bgElevated

                Text {
                    id: readMoreLbl
                    anchors.centerIn: parent
                    text: "Read more"
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Theme.fgMuted
                }

                MouseArea {
                    id: rmMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openDetails()
                }
            }
        }
    }
}
