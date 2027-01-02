pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import "../../core"
import "../../services"
import "../common"

// Penpot 08 / Application Launcher (1088x576 r=18 outer, 1056x544 r=14 inner, 544px ImageMagick artwork + 92% search input)
PanelWindow {
    id: win

    property string query: ""
    property int selectedIndex: 0
    property bool artworkFallback: false

    readonly property string fallbackArtworkSource: {
        if (WallpaperService.currentPoster && WallpaperService.currentPoster.length > 0)
            return WallpaperService.fileUrl(WallpaperService.currentPoster);
        return WallpaperService.fileUrl(Config.homeDir + "/.local/share/bg");
    }

    readonly property var results: {
        // Reactively depend on launch history revision
        const _histRev = AppHistoryService.revision;
        const q = query.trim().toLowerCase();
        const keywords = q.length > 0 ? q.split(/\s+/) : [];
        const apps = DesktopEntries.applications.values;
        const matched = [];

        for (let i = 0; i < apps.length; i++) {
            const app = apps[i];
            if (!app || app.noDisplay)
                continue;
            const title = app.name || app.id || "";
            const name = title.toLowerCase();
            const generic = (app.genericName || "").toLowerCase();
            const comment = (app.comment || "").toLowerCase();
            const id = (app.id || "").toLowerCase();
            const execStr = (app.execString || "").toLowerCase();
            const kw = app.keywords ? app.keywords.join(" ").toLowerCase() : "";
            const subtitle = app.comment || app.genericName || "";
            const histScore = AppHistoryService.getScore(app);

            if (q.length === 0) {
                matched.push({
                    score: histScore,
                    histScore: histScore,
                    isGoogle: false,
                    entry: app,
                    title: title,
                    subtitle: subtitle
                });
            } else {
                const searchBlob = name + " " + subtitle.toLowerCase() + " " + id + " " + execStr + " " + kw;
                let allMatch = true;
                for (let k = 0; k < keywords.length; k++) {
                    if (searchBlob.indexOf(keywords[k]) < 0) {
                        allMatch = false;
                        break;
                    }
                }
                if (!allMatch)
                    continue;

                let score = 0;
                if (name.startsWith(q))
                    score = 100 - name.length * 0.01;
                else if (name.indexOf(q) >= 0)
                    score = 50;
                else if (id.indexOf(q) >= 0 || execStr.indexOf(q) >= 0)
                    score = 30;
                else if (generic.indexOf(q) >= 0 || kw.indexOf(q) >= 0)
                    score = 20;
                else if (comment.indexOf(q) >= 0)
                    score = 10;
                else
                    score = 15; // multi-keyword match across fields

                score += histScore * 10;
                matched.push({
                    score: score,
                    histScore: histScore,
                    isGoogle: false,
                    entry: app,
                    title: title,
                    subtitle: subtitle
                });
            }
        }

        matched.sort((a, b) => {
            if (b.score !== a.score)
                return b.score - a.score;
            if (b.histScore !== a.histScore)
                return b.histScore - a.histScore;
            return a.title.localeCompare(b.title);
        });

        // Deduplicate identical name + subtitle + icon entries (matches Rystal-shell getUniqueResults)
        const out = [];
        const seen = {};
        for (let i = 0; i < matched.length && out.length < 60; i++) {
            const m = matched[i];
            const dedupKey = m.title + "\u0000" + m.subtitle + "\u0000" + ((m.entry && m.entry.icon) || "");
            if (seen[dedupKey])
                continue;
            seen[dedupKey] = true;
            out.push(m);
        }

        // Penpot 08 Rule 03: Always append 1 Google search row when query is non-empty
        if (query.trim().length > 0) {
            out.push({
                score: -1,
                histScore: 0,
                isGoogle: true,
                entry: null,
                title: "Search \"" + query.trim() + "\"",
                subtitle: "Search on Google"
            });
        }
        return out;
    }

    onQueryChanged: {
        selectedIndex = 0;
        resultsList.contentY = 0;
    }

    function moveSelection(delta) {
        if (results.length === 0)
            return;
        selectedIndex = (selectedIndex + delta + results.length) % results.length;
        resultsList.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    function activateItem(idx) {
        if (idx < 0 || idx >= results.length)
            return;
        const item = results[idx];
        const trimmed = query.trim();
        ShellState.closePanels();
        if (item.isGoogle) {
            const url = "https://www.google.com/search?q=" + encodeURIComponent(trimmed);
            Config.launchApp(["xdg-open", url]);
        } else if (item.entry) {
            AppHistoryService.recordLaunch(item.entry);
            Config.launchDesktopEntry(item.entry);
        }
    }

    Component.onCompleted: {
        if (!WallpaperService.currentPoster)
            WallpaperService.refreshStatus();
        searchInput.forceActiveFocus();
    }

    WlrLayershell.namespace: "kamimusubi-launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    HyprlandFocusGrab {
        active: true
        windows: ShellState.focusGrabWindows([win])
        onCleared: ShellState.closePanels()
    }

    implicitWidth: Math.min(1088, screen ? screen.width - 80 : 1088)
    implicitHeight: Math.min(576, screen ? screen.height - 80 : 576)
    exclusiveZone: 0
    color: "transparent"

    Rectangle {
        id: outerFrame
        anchors.fill: parent
        radius: 18
        color: Theme.panelSurface
        border.width: Theme.windowBorderWidth
        border.color: Theme.windowBorder

        Rectangle {
            id: innerPanel
            anchors.fill: parent
            anchors.margins: 16
            radius: 14
            color: Theme.cardSurface

            readonly property int artworkWidth: Math.min(544, Math.floor(width * 544 / 1056))
            readonly property int listX: artworkWidth + 32
            readonly property int listWidth: Math.max(240, width - listX - 40)

            // Always-layered rounded left-corner mask for artwork (matches innerPanel radius: 14)
            Rectangle {
                id: artCornerMask
                x: 0
                y: 0
                width: innerPanel.artworkWidth
                height: innerPanel.height
                topLeftRadius: 14
                bottomLeftRadius: 14
                topRightRadius: 0
                bottomRightRadius: 0
                color: "#ffffff"
                visible: false
                layer.enabled: true
            }

            // Left Artwork (Penpot Rule 02: 544x544 ImageMagick launcher_bg.png with diagonal right alpha cut)
            Item {
                id: artClip
                x: 0
                y: 0
                width: innerPanel.artworkWidth
                height: innerPanel.height
                clip: true
                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: artCornerMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }

                Image {
                    id: artImage
                    anchors.fill: parent
                    source: win.artworkFallback ? win.fallbackArtworkSource : ("file://" + Config.launcherBgPath)
                    fillMode: Image.PreserveAspectCrop
                    cache: false
                    asynchronous: true
                    smooth: true
                    onStatusChanged: {
                        if (status === Image.Error && !win.artworkFallback)
                            win.artworkFallback = true;
                    }
                }
            }

            // Penpot 08 Rule 01: Search input at 92% opacity over artwork (x:12, y:470, 424x52, r:8)
            Rectangle {
                id: searchBox
                x: 12
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 22
                width: Math.max(220, Math.min(424, innerPanel.artworkWidth - 120))
                height: 52
                radius: 8
                color: Theme.searchSurface
                border.width: searchInput.activeFocus ? 1.5 : 1
                border.color: searchInput.activeFocus ? Theme.focusRing : Theme.cardBorder
                z: 2

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.IBeamCursor
                    onPressed: mouse => {
                        searchInput.forceActiveFocus();
                        mouse.accepted = false;
                    }
                }

                TextInput {
                    id: searchInput
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    text: win.query
                    onTextChanged: win.query = text
                    font.family: Theme.fontJp
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    color: Theme.fg
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.fgOnAccent
                    clip: true

                    cursorDelegate: Rectangle {
                        id: customCaret
                        width: 1.5
                        color: Theme.focusRing
                        visible: searchInput.activeFocus && !searchInput.inputMethodComposing

                        SequentialAnimation on opacity {
                            id: caretBlink
                            running: customCaret.visible
                            loops: Animation.Infinite
                            NumberAnimation {
                                from: 1.0
                                to: 1.0
                                duration: 530
                            }
                            NumberAnimation {
                                from: 0.0
                                to: 0.0
                                duration: 530
                            }
                        }

                        Connections {
                            target: searchInput
                            function onCursorPositionChanged() {
                                customCaret.opacity = 1.0;
                                caretBlink.restart();
                            }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        visible: searchInput.text.length === 0 && !searchInput.inputMethodComposing
                        text: "Search apps..."
                        font.family: Theme.fontJp
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        color: Theme.fgMuted
                        elide: Text.ElideRight
                    }

                    // Penpot 08 Rule 04: Respect IME preedit state
                    Keys.onUpPressed: event => {
                        if (searchInput.inputMethodComposing) {
                            event.accepted = false;
                            return;
                        }
                        win.moveSelection(-1);
                    }

                    Keys.onDownPressed: event => {
                        if (searchInput.inputMethodComposing) {
                            event.accepted = false;
                            return;
                        }
                        win.moveSelection(1);
                    }

                    Keys.onReturnPressed: event => {
                        if (searchInput.inputMethodComposing) {
                            event.accepted = false;
                            return;
                        }
                        win.activateItem(win.selectedIndex);
                    }

                    Keys.onEnterPressed: event => {
                        if (searchInput.inputMethodComposing) {
                            event.accepted = false;
                            return;
                        }
                        win.activateItem(win.selectedIndex);
                    }

                    Keys.onEscapePressed: event => {
                        if (searchInput.inputMethodComposing) {
                            event.accepted = false;
                            return;
                        }
                        ShellState.closePanels();
                    }

                    Keys.onPressed: event => {
                        if (searchInput.inputMethodComposing)
                            return;
                        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_N) {
                            win.moveSelection(1);
                            event.accepted = true;
                        } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_P) {
                            win.moveSelection(-1);
                            event.accepted = true;
                        }
                    }
                }
            }

            // Right Results Viewport (Penpot 08: x:576, y:24, w:440, h:496)
            ListView {
                id: resultsList
                x: innerPanel.listX
                y: 24
                width: innerPanel.listWidth
                height: innerPanel.height - 48
                spacing: 11
                clip: true
                model: win.results
                currentIndex: win.selectedIndex
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: rowItem
                    required property var modelData
                    required property int index

                    readonly property bool selected: index === win.selectedIndex
                    readonly property string iconUrl: (!modelData.isGoogle && modelData.entry && modelData.entry.icon) ? Quickshell.iconPath(modelData.entry.icon, true) : ""
                    readonly property bool hasAppIcon: iconUrl.length > 0 && appIcon.status !== Image.Error

                    width: resultsList.width
                    height: 66
                    radius: 8
                    color: (!selected && rowMa.containsMouse) ? Theme.hoverSurface : "transparent"

                    Behavior on color {
                        ColorAnimation {
                            duration: 90
                        }
                    }

                    // Selected row horizontal glass gradient highlight
                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        opacity: rowItem.selected ? 1.0 : 0.0
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.focusRing, 0.85)
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop {
                                position: 0.0
                                color: Theme.withAlpha(Theme.blend(Theme.activeSurface, Theme.accentSubtle, 0.24), 0.92)
                            }
                            GradientStop {
                                position: 0.55
                                color: Theme.withAlpha(Theme.blend(Theme.activeSurface, Theme.accent, 0.18), 0.78)
                            }
                            GradientStop {
                                position: 1.0
                                color: Theme.withAlpha(Theme.bgCard, 0.36)
                            }
                        }

                        Behavior on opacity {
                            NumberAnimation {
                                duration: 110
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    // App Icon (36x36 at x:20, y:15, bare without container box)
                    IconImage {
                        id: appIcon
                        visible: !rowItem.modelData.isGoogle && rowItem.hasAppIcon
                        x: 20
                        y: 15
                        width: 36
                        height: 36
                        source: rowItem.iconUrl
                        implicitSize: 36
                        mipmap: true
                        asynchronous: true
                    }

                    // Fallback App Icon (when desktop entry has no resolvable icon)
                    LucideIcon {
                        visible: !rowItem.modelData.isGoogle && !rowItem.hasAppIcon
                        x: 24
                        y: 19
                        name: "layout-grid"
                        size: 28
                        color: rowItem.selected ? Theme.accentSubtle : Theme.fgMuted
                    }

                    // Google Web Search Icon (Lucide globe 32x32 at x:22, y:17)
                    LucideIcon {
                        visible: rowItem.modelData.isGoogle
                        x: 22
                        y: 17
                        name: "globe"
                        size: 32
                        color: rowItem.selected ? Theme.accentSubtle : Theme.fgMuted
                    }

                    // App / Name (x:87, y:14, 16px Regular; centered vertically if no description)
                    Text {
                        x: 87
                        y: rowItem.modelData.subtitle.length > 0 ? 14 : Math.round((rowItem.height - height) / 2)
                        width: Math.max(0, rowItem.width - 87 - 16)
                        text: rowItem.modelData.title
                        elide: Text.ElideRight
                        font.family: Theme.fontJp
                        font.pixelSize: 16
                        font.weight: Font.Normal
                        color: rowItem.selected ? Theme.accentSubtle : Theme.fg
                    }

                    // App / Description (x:87, y:35, 12px SemiBold)
                    Text {
                        visible: rowItem.modelData.subtitle.length > 0
                        x: 87
                        y: 35
                        width: Math.max(0, rowItem.width - 87 - 16)
                        text: rowItem.modelData.subtitle
                        elide: Text.ElideRight
                        font.family: Theme.fontJp
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.fgMuted
                    }

                    MouseArea {
                        id: rowMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.activateItem(rowItem.index)
                    }
                }
            }

            // Right Scrollbar Thumb (Penpot 08: x:1048, w:4, r:2, fgMuted @ 65%)
            Rectangle {
                id: scrollThumb
                readonly property real trackY: 33
                readonly property real trackHeight: Math.max(40, innerPanel.height - 66)
                readonly property bool overflow: resultsList.contentHeight > resultsList.height + 1
                readonly property real thumbH: Math.max(36, Math.min(trackHeight, Math.round(trackHeight * resultsList.visibleArea.heightRatio)))
                readonly property real maxTravel: Math.max(0, trackHeight - thumbH)
                readonly property real scrollFrac: {
                    const maxY = Math.max(1, resultsList.contentHeight - resultsList.height);
                    return Math.max(0, Math.min(1, resultsList.contentY / maxY));
                }

                visible: overflow
                anchors.right: parent.right
                anchors.rightMargin: 4
                y: trackY + Math.round(scrollFrac * maxTravel)
                width: 4
                height: thumbH
                radius: 2
                color: Theme.withAlpha(Theme.fgMuted, 0.65)
            }

            // Crisp 1px Inner Panel Border Overlay (frames left artwork corners cleanly)
            Rectangle {
                anchors.fill: parent
                radius: 14
                color: "transparent"
                border.width: 1
                border.color: Theme.cardBorder
                z: 5
            }
        }
    }
}
