import QtQuick
import Quickshell.Services.Mpris
import "../../core"
import "../common"

// Penpot 38 / メディア (Media Source Selector Subpage)
Column {
    id: root

    property bool sourcePopupOpen: false

    signal back()
    signal requestSourcePopup(real triggerBottomY)

    readonly property var players: Mpris.players.values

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
        visible: root.players.length === 0
        width: parent.width
        text: "No active media players."
        font.family: Theme.fontJp
        font.pixelSize: 12
        color: Theme.fgMuted
    }

    Repeater {
        model: root.players

        delegate: Rectangle {
            required property var modelData
            required property int index
            readonly property bool isSelected: {
                if (!modelData) return false;
                if (ShellState.selectedMediaPlayer.length > 0)
                    return modelData.identity === ShellState.selectedMediaPlayer;
                return index === 0;
            }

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
                    color: isSelected ? Theme.accentSubtle : Theme.fgMuted
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 54
                    spacing: 2

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: modelData ? (modelData.identity || "Player") : ""
                        font.family: Theme.fontJp
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: {
                            if (!modelData) return "";
                            if (modelData.isPlaying && modelData.trackTitle)
                                return modelData.trackTitle + (modelData.trackArtist ? (" · " + modelData.trackArtist) : "");
                            return modelData.isPlaying ? "Playing" : "Paused";
                        }
                        font.family: Theme.fontJp
                        font.pixelSize: 12
                        color: isSelected ? Theme.accentSubtle : Theme.fgMuted
                    }
                }

                LucideIcon {
                    visible: isSelected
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
                    if (modelData)
                        ShellState.selectedMediaPlayer = modelData.identity || "";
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
