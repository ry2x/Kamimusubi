import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import "../../core"
import "../../services"
import "../common"

// Penpot 04 / 20 / 23 / 24 / 40 Control Center Media Card
// Regular 140px / Compact 120px, real PipeWire FFT 40-bar spectrum backdrop, source popup & details button
Rectangle {
    id: root

    property bool compact: false
    property bool showDetailsButton: true
    property bool sourcePopupOpen: false

    signal openDetails()
    signal requestSourcePopup(real triggerBottomY)

    readonly property var players: Mpris.players.values
    readonly property var player: {
        if (!players || players.length === 0)
            return null;
        if (ShellState.selectedMediaPlayer.length > 0) {
            for (let i = 0; i < players.length; i++) {
                if (players[i] && players[i].identity === ShellState.selectedMediaPlayer)
                    return players[i];
            }
        }
        for (let i = 0; i < players.length; i++) {
            if (players[i] && players[i].isPlaying)
                return players[i];
        }
        return players[0];
    }

    readonly property bool isPlaying: !!(player && player.isPlaying)
    readonly property bool canSeek: !!(player && player.canSeek && player.length > 0)

    Binding {
        target: CavaService
        property: "active"
        value: !!root.player
    }

    function fmtSec(s) {
        if (!s || isNaN(s) || s < 0)
            return "0:00";
        const total = Math.floor(s);
        const m = Math.floor(total / 60);
        const rem = total % 60;
        return m + ":" + String(rem).padStart(2, "0");
    }

    function resolvePlayerIcon(p) {
        if (!p) return "";
        const cands = [];
        if (p.desktopEntry) cands.push(p.desktopEntry);
        if (p.identity) {
            cands.push(p.identity.toLowerCase().replace(/\s+/g, "-"));
            cands.push(p.identity.toLowerCase().split(/\s+/)[0]);
        }
        for (let i = 0; i < cands.length; i++) {
            const de = DesktopEntries.byId(cands[i]);
            if (de && de.icon) {
                const resolved = Quickshell.iconPath(de.icon, true);
                if (resolved) return resolved;
            }
            const direct = Quickshell.iconPath(cands[i], true);
            if (direct) return direct;
        }
        return "";
    }

    readonly property string playerIconSource: resolvePlayerIcon(player)

    height: player ? (compact ? 120 : 140) : (compact ? 64 : 74)
    radius: 14
    color: Theme.cardSurface
    border.width: 1
    border.color: Theme.cardBorder
    clip: true

    // Penpot 24 / 11: Real-time PipeWire 40-bar Audio Spectrum Background with top-to-bottom alpha/luminance gradient
    Item {
        visible: !!root.player
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.compact ? 120 : 140
        opacity: 0.42

        Row {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.bottomMargin: root.compact ? 8 : 28
            height: root.compact ? 94 : 96
            spacing: 4

            Repeater {
                model: CavaService.barCount

                delegate: Item {
                    required property int index
                    width: Math.max(3, (parent.width - (CavaService.barCount - 1) * 4) / CavaService.barCount)
                    height: parent.height

                    readonly property real level: (CavaService.bars && index < CavaService.bars.length)
                        ? CavaService.bars[index]
                        : 0.0

                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: parent.level > 0.01 ? Math.max(3, Math.round(parent.height * parent.level)) : 0
                        radius: Math.min(2.5, width / 2)

                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Theme.withAlpha(Theme.blend(Theme.accentSubtle, Theme.fg, 0.28), 0.90) }
                            GradientStop { position: 1.0; color: Theme.withAlpha(Theme.accent, 0.28) }
                        }

                        Behavior on height {
                            NumberAnimation { duration: 45 }
                        }
                    }
                }
            }
        }
    }

    // Empty state (Penpot 40: メディア：対象なし)
    Row {
        visible: !root.player
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12

        Rectangle {
            width: 38
            height: 38
            radius: 10
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.bgElevated

            LucideIcon {
                anchors.centerIn: parent
                name: "music"
                size: 18
                color: Theme.fgMuted
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Text {
                text: "No media playing"
                font.family: Theme.fontJp
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.fg
            }

            Text {
                text: "Start playing media to control it here"
                font.family: Theme.fontJp
                font.pixelSize: 11
                color: Theme.fgMuted
            }
        }
    }

    // Active Player View
    Column {
        visible: !!root.player
        anchors.fill: parent
        spacing: 0

        Item {
            width: parent.width
            height: root.compact ? 120 : 140

            // Album Artwork (Regular 68x68 r=9 / Compact 48x48 r=10)
            Rectangle {
                id: artBox
                x: 14
                y: root.compact ? 12 : 14
                width: root.compact ? 48 : 68
                height: root.compact ? 48 : 68
                radius: root.compact ? 10 : 9
                color: Theme.bgElevated

                Rectangle {
                    id: artMask
                    anchors.fill: parent
                    radius: artBox.radius
                    visible: false
                    layer.enabled: true
                    layer.smooth: true
                }

                Item {
                    anchors.fill: parent
                    clip: true
                    layer.enabled: artImg.status === Image.Ready
                    layer.smooth: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: artMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0
                    }

                    Image {
                        id: artImg
                        anchors.fill: parent
                        source: root.player ? (root.player.trackArtUrl || "") : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(128, 128)
                        cache: false
                        asynchronous: true
                        smooth: true
                    }
                }

                LucideIcon {
                    anchors.centerIn: parent
                    visible: artImg.status !== Image.Ready
                    name: "music"
                    size: root.compact ? 20 : 24
                    color: Theme.fgMuted
                }
            }

            // Track Title & Artist (Penpot 20: Title 16px, Artist 12px)
            Column {
                anchors.left: artBox.right
                anchors.leftMargin: 12
                anchors.right: sourcePill.left
                anchors.rightMargin: 8
                y: root.compact ? 10 : 12
                spacing: 2

                MarqueeText {
                    width: parent.width
                    text: root.player ? (root.player.trackTitle || "Unknown Track") : ""
                    font.family: Theme.fontJp
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }

                MarqueeText {
                    width: parent.width
                    text: root.player ? (root.player.trackArtist || root.player.trackAlbum || (root.canSeek ? "" : "Seeking unavailable")) : ""
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }
            }

            // Top-right Source Identity Dropdown Trigger (Penpot 04-23: 106x32 r=8 bgElevated + 1px border + app icon)
            Rectangle {
                id: sourcePill
                anchors.right: parent.right
                anchors.rightMargin: 14
                y: 8
                width: Math.min(126, Math.max(88, srcRow.implicitWidth + 18))
                height: 32
                radius: 8
                color: srcMa.pressed
                    ? Theme.pressedSurface
                    : (srcMa.containsMouse || root.sourcePopupOpen ? Theme.hoverSurface : Theme.bgElevated)
                border.width: 1
                border.color: root.sourcePopupOpen ? Theme.focusRing : Theme.cardBorder

                Row {
                    id: srcRow
                    anchors.centerIn: parent
                    spacing: 6

                    Item {
                        width: 16
                        height: 16
                        anchors.verticalCenter: parent.verticalCenter

                        Image {
                            anchors.fill: parent
                            visible: root.playerIconSource.length > 0 && status === Image.Ready
                            source: root.playerIconSource
                            sourceSize: Qt.size(32, 32)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }

                        LucideIcon {
                            anchors.centerIn: parent
                            visible: root.playerIconSource.length === 0
                            name: "app-window"
                            size: 14
                            color: Theme.fgMuted
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(64, implicitWidth)
                        text: root.player ? (root.player.identity || "Player") : ""
                        elide: Text.ElideRight
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        color: Theme.fgMuted
                    }

                    LucideIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "chevron-down"
                        size: 12
                        color: Theme.fgMuted
                        rotation: root.sourcePopupOpen ? 180 : 0
                    }
                }

                MouseArea {
                    id: srcMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const pt = sourcePill.mapToItem(null, 0, sourcePill.height + 4);
                        root.requestSourcePopup(pt.y);
                    }
                }
            }

            // Transport Row (Penpot 20: Shuffle, Prev, Play/Pause 36x36, Next, Repeat + right Details)
            Row {
                anchors.left: artBox.right
                anchors.leftMargin: 10
                y: root.compact ? 70 : 68
                spacing: 6

                MediaCtrlBtn {
                    iconName: "shuffle"
                    active: !!(root.player && root.player.shuffle)
                    enabled: !!(root.player && root.player.canControl)
                    onClicked: if (root.player) root.player.shuffle = !root.player.shuffle
                }

                MediaCtrlBtn {
                    iconName: "skip-back"
                    enabled: !!(root.player && root.player.canGoPrevious)
                    onClicked: if (root.player) root.player.previous()
                }

                Rectangle {
                    width: 36
                    height: 36
                    radius: 18
                    anchors.verticalCenter: parent.verticalCenter
                    color: playMa.pressed
                        ? Theme.pressedSurface
                        : (playMa.containsMouse ? Theme.hoverSurface : Theme.bgHover)

                    LucideIcon {
                        anchors.centerIn: parent
                        name: root.isPlaying ? "pause" : "play"
                        size: 16
                        color: Theme.fg
                    }

                    MouseArea {
                        id: playMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.player && root.player.canTogglePlaying) root.player.togglePlaying()
                    }
                }

                MediaCtrlBtn {
                    iconName: "skip-forward"
                    enabled: !!(root.player && root.player.canGoNext)
                    onClicked: if (root.player) root.player.next()
                }

                MediaCtrlBtn {
                    iconName: "repeat"
                    active: !!(root.player && root.player.loopState !== MprisLoopState.None)
                    enabled: !!(root.player && root.player.canControl)
                    onClicked: {
                        if (!root.player) return;
                        root.player.loopState = (root.player.loopState === MprisLoopState.None)
                            ? MprisLoopState.Playlist
                            : MprisLoopState.None;
                    }
                }
            }

            // Right Details Button (Penpot 04-23: 32x32 r=8 bgElevated + 1px border)
            Rectangle {
                visible: root.showDetailsButton
                anchors.right: parent.right
                anchors.rightMargin: 14
                y: root.compact ? 72 : 70
                width: 32
                height: 32
                radius: 8
                color: detMa.containsMouse ? Theme.hoverSurface : Theme.bgElevated
                border.width: 1
                border.color: Theme.cardBorder

                LucideIcon {
                    anchors.centerIn: parent
                    name: "chevron-right"
                    size: 15
                    color: Theme.fgMuted
                }

                MouseArea {
                    id: detMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openDetails()
                }
            }

            // Seekbar + Elapsed / Duration (Regular mode only — Penpot 20/24/40)
            Column {
                visible: !root.compact
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.bottomMargin: 8
                spacing: 4

                Rectangle {
                    id: progTrack
                    width: parent.width
                    height: 3
                    radius: 1.5
                    color: Theme.bgPressed

                    readonly property real frac: (root.player && root.player.length > 0)
                        ? Math.max(0, Math.min(1, root.player.position / root.player.length))
                        : 0

                    Rectangle {
                        width: Math.round(progTrack.width * progTrack.frac)
                        height: parent.height
                        radius: 1.5
                        color: Theme.accentSubtle
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.topMargin: -6
                        anchors.bottomMargin: -6
                        enabled: root.canSeek
                        cursorShape: root.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: mouse => {
                            if (root.canSeek) {
                                const ratio = Math.max(0, Math.min(1, mouse.x / Math.max(1, width)));
                                root.player.position = ratio * root.player.length;
                            }
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: 15

                    Text {
                        anchors.left: parent.left
                        text: root.player ? root.fmtSec(root.player.position) : "0:00"
                        font.family: Theme.fontUi
                        font.pixelSize: 11
                        color: Theme.fgMuted
                    }

                    Text {
                        anchors.right: parent.right
                        text: root.canSeek ? root.fmtSec(root.player.length) : "Live / Unseekable"
                        font.family: Theme.fontJp
                        font.pixelSize: 11
                        color: Theme.fgMuted
                    }
                }
            }
        }
    }

    Timer {
        interval: 1000
        running: root.isPlaying
        repeat: true
        onTriggered: {
            if (root.player)
                root.player.positionChanged();
        }
    }

    component MediaCtrlBtn: Rectangle {
        id: mBtn
        property string iconName: "play"
        property bool active: false
        signal clicked()

        width: 30
        height: 30
        radius: 15
        anchors.verticalCenter: parent.verticalCenter
        color: mMa.containsMouse ? Theme.hoverSurface : "transparent"
        opacity: enabled ? 1.0 : 0.4

        LucideIcon {
            anchors.centerIn: parent
            name: mBtn.iconName
            size: 15
            color: mBtn.active ? Theme.accentSubtle : Theme.fgMuted
        }

        MouseArea {
            id: mMa
            anchors.fill: parent
            enabled: mBtn.enabled
            hoverEnabled: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: mBtn.clicked()
        }
    }
}
