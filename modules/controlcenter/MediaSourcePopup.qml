pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../../core"
import "../../services"
import "../common"

// Penpot 04-23 / CC media / Source dropdown · Dark (220px floating popup, r=12)
Rectangle {
    id: root

    signal dismissed

    // Resolve player icon directly from icon theme names to avoid loading DesktopEntries
    // into the resident shell process.
    function resolveIcon(p) {
        if (!p)
            return "";
        const cands = [];
        function addCand(v) {
            if (!v || cands.indexOf(v) >= 0)
                return;
            cands.push(v);
        }
        if (p.desktopEntry) {
            const de = String(p.desktopEntry).replace(/\.desktop$/i, "");
            addCand(de);
            addCand(de.toLowerCase());
            const tail = de.split(".").pop();
            addCand(tail);
            addCand(tail.toLowerCase());
        }
        if (p.identity) {
            const lower = String(p.identity).toLowerCase().trim();
            addCand(lower.replace(/\s+/g, "-"));
            addCand(lower.split(/\s+/)[0]);
        }
        for (let i = 0; i < cands.length; i++) {
            const direct = Quickshell.iconPath(cands[i], true);
            if (direct)
                return direct;
        }
        return "";
    }

    width: 220
    height: Math.min(300, contentCol.implicitHeight + 16)
    radius: 12
    color: Theme.bgCard
    border.width: 1
    border.color: Theme.cardBorder
    clip: true

    // Absorb clicks inside popup so backdrop doesn't dismiss prematurely
    MouseArea {
        anchors.fill: parent
        z: -1
    }

    Column {
        id: contentCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 8
        spacing: 4

        Text {
            leftPadding: 4
            topPadding: 2
            bottomPadding: 2
            text: "Playback source"
            font.family: Theme.fontUi
            font.pixelSize: 12
            font.weight: Font.Medium
            color: Theme.fgMuted
        }

        Text {
            visible: MediaService.players.length === 0
            leftPadding: 4
            text: "No media sources"
            font.family: Theme.fontJp
            font.pixelSize: 12
            color: Theme.fgMuted
        }

        Repeater {
            model: MediaService.players

            delegate: Rectangle {
                id: optRow
                required property var modelData
                readonly property bool selected: !!modelData && modelData === MediaService.player
                readonly property string iconSource: root.resolveIcon(modelData)

                width: contentCol.width
                height: 44
                radius: 8
                color: selected ? Theme.activeSurface : (optMa.pressed ? Theme.pressedSurface : (optMa.containsMouse ? Theme.hoverSurface : "transparent"))

                Behavior on color {
                    ColorAnimation {
                        duration: 100
                    }
                }

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    Item {
                        width: 18
                        height: 18
                        anchors.verticalCenter: parent.verticalCenter

                        Image {
                            anchors.fill: parent
                            visible: optRow.iconSource.length > 0 && status === Image.Ready
                            source: optRow.iconSource
                            sourceSize: Qt.size(36, 36)
                            cache: false
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }

                        LucideIcon {
                            anchors.centerIn: parent
                            visible: optRow.iconSource.length === 0
                            name: "app-window"
                            size: 16
                            color: Theme.fgMuted
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 52
                        spacing: 1

                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: optRow.modelData ? (optRow.modelData.identity || "Player") : ""
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: optRow.selected ? Font.DemiBold : Font.Medium
                            color: Theme.fg
                        }

                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: (optRow.modelData && optRow.modelData.isPlaying) ? "Playing" : "Paused"
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                            color: Theme.fgMuted
                        }
                    }

                    LucideIcon {
                        visible: optRow.selected
                        anchors.verticalCenter: parent.verticalCenter
                        name: "check"
                        size: 16
                        color: Theme.accentSubtle
                    }
                }

                MouseArea {
                    id: optMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (optRow.modelData)
                            MediaService.select(optRow.modelData);
                        root.dismissed();
                    }
                }
            }
        }
    }
}
