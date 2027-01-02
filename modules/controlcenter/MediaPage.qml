pragma ComponentBehavior: Bound
import QtQuick
import "../../core"
import "../../services"
import "../common"

// Penpot 38 / メディア (Media Source Selector Subpage)
Column {
    id: root

    property bool sourcePopupOpen: false

    signal back
    signal requestSourcePopup(real triggerBottomY)

    spacing: 10

    Row {
        width: parent.width
        spacing: 10

        IconButton {
            iconName: "chevron-left"
            onClicked: root.back()
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            Text {
                text: "Media"
                font.family: Theme.fontJp
                font.pixelSize: 19
                font.weight: Font.DemiBold
                color: Theme.fg
            }
            Text {
                text: "Choose active media source"
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fgMuted
            }
        }
    }

    MediaCard {
        width: parent.width
        showDetailsButton: false
        sourcePopupOpen: root.sourcePopupOpen
        onRequestSourcePopup: triggerBottomY => root.requestSourcePopup(triggerBottomY)
    }

    Text {
        text: "Sources"
        font.family: Theme.fontJp
        font.pixelSize: 13
        font.weight: Font.DemiBold
        color: Theme.fgMuted
    }

    Text {
        visible: MediaService.players.length === 0
        width: parent.width
        text: "No active media players."
        font.family: Theme.fontJp
        font.pixelSize: 12
        color: Theme.fgMuted
    }

    Repeater {
        model: MediaService.players

        delegate: Rectangle {
            id: playerItem
            required property var modelData
            readonly property bool isSelected: !!modelData && modelData === MediaService.player

            width: root.width
            height: 54
            radius: 12
            color: isSelected ? Theme.activeSurface : (mpMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface)
            border.width: 1
            border.color: isSelected ? Theme.focusRing : Theme.cardBorder

            Row {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "music"
                    size: 16
                    color: playerItem.isSelected ? Theme.accentSubtle : Theme.fgMuted
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 54
                    spacing: 2

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: playerItem.modelData ? (playerItem.modelData.identity || "Player") : ""
                        font.family: Theme.fontJp
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    MarqueeText {
                        width: parent.width
                        text: {
                            if (!playerItem.modelData)
                                return "";
                            if (playerItem.modelData.isPlaying && playerItem.modelData.trackTitle)
                                return playerItem.modelData.trackTitle + (playerItem.modelData.trackArtist ? (" · " + playerItem.modelData.trackArtist) : "");
                            return playerItem.modelData.isPlaying ? "Playing" : "Paused";
                        }
                        font.family: Theme.fontJp
                        font.pixelSize: 12
                        color: playerItem.isSelected ? Theme.accentSubtle : Theme.fgMuted
                    }
                }

                LucideIcon {
                    visible: playerItem.isSelected
                    anchors.verticalCenter: parent.verticalCenter
                    name: "check"
                    size: 15
                    color: Theme.accentSubtle
                }
            }

            MouseArea {
                id: mpMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (playerItem.modelData)
                        MediaService.select(playerItem.modelData);
                }
            }
        }
    }

    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: "Playback controls apply only to the selected source."
        font.family: Theme.fontJp
        font.pixelSize: 12
        color: Theme.fgMuted
    }
}
