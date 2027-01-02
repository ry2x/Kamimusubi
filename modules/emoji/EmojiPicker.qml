import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../core"
import "../../services"
import "../common"

// Penpot 12 / Emoji Picker (848x536, r=20: Header + Search + 10-category Grid + Preview Pane + Footer Shortcuts)
PanelWindow {
    id: win

    readonly property int columns: 10
    property string query: ""
    property int activeCategory: 0 // 0 = Recent (+ Smileys), 1..9 = Unicode categories
    property int selectedFlatIndex: 0

    readonly property bool isSearching: query.trim().length > 0

    // Rebuilt whenever catalog loads, recents change, category switches, or search query changes
    readonly property var viewModel: {
        // Explicit reactive dependencies
        const _loaded = EmojiService.loaded;
        const _recents = EmojiService.recentGlyphs;
        const _all = EmojiService.allEmojis;

        const rows = [];
        const flat = [];
        const flatToPos = [];
        const emojiRowIndices = [];

        function appendSection(title, countText, entries) {
            if (!entries || entries.length === 0)
                return;
            rows.push({
                type: "header",
                title: title,
                countText: countText || ""
            });
            for (let i = 0; i < entries.length; i += columns) {
                const slice = entries.slice(i, i + columns);
                const startFlat = flat.length;
                const rowIdx = rows.length;
                emojiRowIndices.push(rowIdx);
                for (let c = 0; c < slice.length; c++) {
                    flat.push(slice[c]);
                    flatToPos.push({
                        rowIdx: rowIdx,
                        emojiRowPos: emojiRowIndices.length - 1,
                        col: c
                    });
                }
                rows.push({
                    type: "row",
                    items: slice,
                    startFlatIndex: startFlat
                });
            }
        }

        if (isSearching) {
            const matches = EmojiService.search(query);
            const countLabel = matches.length === 1 ? "1 match" : (matches.length + " matches");
            appendSection("Search results", countLabel, matches);
        } else if (activeCategory === 0) {
            const recents = EmojiService.entriesForCategory(0);
            const smileys = EmojiService.entriesForCategory(1);
            appendSection("Recently used", "", recents);
            appendSection("Smileys & emotion", "", smileys);
        } else {
            const cat = EmojiService.categories[activeCategory];
            const entries = EmojiService.entriesForCategory(activeCategory);
            appendSection(cat ? cat.label : "", "", entries);
        }

        return {
            rows: rows,
            flat: flat,
            flatToPos: flatToPos,
            emojiRowIndices: emojiRowIndices
        };
    }

    readonly property var flatItems: (viewModel && viewModel.flat) ? viewModel.flat : []
    readonly property bool hasResults: flatItems.length > 0
    readonly property var selectedEntry: (selectedFlatIndex >= 0 && selectedFlatIndex < flatItems.length) ? flatItems[selectedFlatIndex] : null

    function ensureSelectionVisible(flatIdx) {
        const pos = viewModel.flatToPos[flatIdx];
        if (!pos)
            return;
        // Include section header directly above the very first row so it isn't clipped off-screen
        if (pos.rowIdx === 1)
            emojiList.positionViewAtIndex(0, ListView.Contain);
        else
            emojiList.positionViewAtIndex(pos.rowIdx, ListView.Contain);
    }

    function selectFlatIndex(idx) {
        const total = flatItems.length;
        if (total === 0) {
            selectedFlatIndex = -1;
            return;
        }
        const clamped = Math.max(0, Math.min(idx, total - 1));
        selectedFlatIndex = clamped;
        ensureSelectionVisible(clamped);
    }

    function moveHorizontal(delta) {
        if (!hasResults)
            return;
        selectFlatIndex(selectedFlatIndex + delta);
    }

    function moveVertical(deltaRows) {
        if (!hasResults)
            return;
        const pos = viewModel.flatToPos[selectedFlatIndex];
        if (!pos) {
            selectFlatIndex(0);
            return;
        }
        const nextEmojiRow = Math.max(0, Math.min(viewModel.emojiRowIndices.length - 1, pos.emojiRowPos + deltaRows));
        const targetRowIdx = viewModel.emojiRowIndices[nextEmojiRow];
        const targetRow = viewModel.rows[targetRowIdx];
        if (!targetRow || !targetRow.items || targetRow.items.length === 0)
            return;
        const targetCol = Math.min(pos.col, targetRow.items.length - 1);
        selectFlatIndex(targetRow.startFlatIndex + targetCol);
    }

    function switchCategory(catId) {
        const count = EmojiService.categories.length;
        const nextId = ((catId % count) + count) % count;
        if (query.length > 0)
            query = "";
        activeCategory = nextId;
        selectedFlatIndex = flatItems.length > 0 ? 0 : -1;
        emojiList.contentY = 0;
        searchInput.forceActiveFocus();
    }

    function clearSearch() {
        query = "";
        selectedFlatIndex = flatItems.length > 0 ? 0 : -1;
        emojiList.contentY = 0;
        searchInput.forceActiveFocus();
    }

    function copySelectedAndClose() {
        if (!selectedEntry || EmojiService.copyInFlight)
            return;
        EmojiService.copyEmoji(selectedEntry);
    }

    onViewModelChanged: {
        const len = (viewModel && viewModel.flat) ? viewModel.flat.length : 0;
        if (len === 0) {
            selectedFlatIndex = -1;
        } else if (selectedFlatIndex < 0 || selectedFlatIndex >= len) {
            selectedFlatIndex = 0;
        }
    }

    onQueryChanged: {
        const len = (viewModel && viewModel.flat) ? viewModel.flat.length : 0;
        selectedFlatIndex = len > 0 ? 0 : -1;
        emojiList.contentY = 0;
    }

    Connections {
        target: EmojiService
        function onCopySucceeded(glyph) {
            ShellState.closePanels();
        }
    }

    Component.onCompleted: {
        selectedFlatIndex = flatItems.length > 0 ? 0 : -1;
        searchInput.forceActiveFocus();
    }

    WlrLayershell.namespace: "kamimusubi-emoji"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    HyprlandFocusGrab {
        active: true
        windows: ShellState.focusGrabWindows([win])
        onCleared: ShellState.closePanels()
    }

    implicitWidth: Math.min(848, screen ? screen.width - 80 : 848)
    implicitHeight: Math.min(536, screen ? screen.height - 80 : 536)
    exclusiveZone: 0
    color: "transparent"

    Rectangle {
        id: outerPanel
        anchors.fill: parent
        radius: 20
        color: Theme.panelSurface
        border.width: Theme.windowBorderWidth
        border.color: Theme.windowBorder

        // Subtle entrance lift matching Kamimusubi overlays
        opacity: 0.0
        scale: 0.985
        Component.onCompleted: enterAnim.start()

        ParallelAnimation {
            id: enterAnim
            NumberAnimation {
                target: outerPanel
                property: "opacity"
                to: 1.0
                duration: 140
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: outerPanel
                property: "scale"
                to: 1.0
                duration: 160
                easing.type: Easing.OutCubic
            }
        }

        // ============================================================
        // Header (y: 24..64): Badge + Title + Search Input + Close
        // ============================================================
        Item {
            id: header
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 24
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            height: 40

            // Heading badge (36x36, r=10, bgControl + accentSubtle smile)
            Rectangle {
                id: headingBadge
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 36
                height: 36
                radius: 10
                color: Theme.bgControl

                LucideIcon {
                    anchors.centerIn: parent
                    name: "smile"
                    size: 22
                    color: Theme.accentSubtle
                }
            }

            // Title ("Emoji Picker", 24px SemiBold)
            Text {
                id: headingTitle
                anchors.left: headingBadge.right
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: "Emoji Picker"
                font.family: Theme.fontUi
                font.pixelSize: 24
                font.weight: Font.DemiBold
                color: Theme.fg
            }

            // Search Input (520x40 on 848px panel, r=10, focusRing border)
            Rectangle {
                id: searchBox
                anchors.left: headingTitle.right
                anchors.leftMargin: 20
                anchors.right: closeBtn.left
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                height: 40
                radius: 10
                color: Theme.cardSurface
                border.width: 1.5
                border.color: searchInput.activeFocus ? Theme.focusRing : Theme.cardBorder

                Behavior on border.color {
                    ColorAnimation {
                        duration: 120
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.IBeamCursor
                    onPressed: mouse => {
                        searchInput.forceActiveFocus();
                        mouse.accepted = false;
                    }
                }

                LucideIcon {
                    id: searchIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 13
                    anchors.verticalCenter: parent.verticalCenter
                    name: "search"
                    size: 18
                    color: Theme.fgMuted
                }

                TextInput {
                    id: searchInput
                    anchors.left: searchIcon.right
                    anchors.leftMargin: 11
                    anchors.right: clearSearchBtn.visible ? clearSearchBtn.left : parent.right
                    anchors.rightMargin: clearSearchBtn.visible ? 6 : 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.query
                    onTextChanged: {
                        if (win.query !== text)
                            win.query = text;
                    }
                    font.family: Theme.fontJp
                    font.pixelSize: 14
                    font.weight: Font.Normal
                    color: Theme.fg
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.fgOnAccent
                    clip: true

                    cursorDelegate: Rectangle {
                        id: customCaret
                        width: 2
                        color: Theme.accentSubtle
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
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: searchInput.text.length === 0 && !searchInput.inputMethodComposing
                        text: "Search emoji by name or keyword"
                        font.family: Theme.fontUi
                        font.pixelSize: 14
                        font.weight: Font.Normal
                        color: Theme.fgMuted
                        elide: Text.ElideRight
                    }

                    // Respect IME preedit state while composing Japanese/CJK queries
                    Keys.onLeftPressed: event => {
                        if (searchInput.inputMethodComposing)
                            return;
                        win.moveHorizontal(-1);
                        event.accepted = true;
                    }
                    Keys.onRightPressed: event => {
                        if (searchInput.inputMethodComposing)
                            return;
                        win.moveHorizontal(1);
                        event.accepted = true;
                    }
                    Keys.onUpPressed: event => {
                        if (searchInput.inputMethodComposing)
                            return;
                        win.moveVertical(-1);
                        event.accepted = true;
                    }
                    Keys.onDownPressed: event => {
                        if (searchInput.inputMethodComposing)
                            return;
                        win.moveVertical(1);
                        event.accepted = true;
                    }
                    Keys.onTabPressed: event => {
                        if (searchInput.inputMethodComposing)
                            return;
                        win.switchCategory(win.activeCategory + 1);
                        event.accepted = true;
                    }
                    Keys.onBacktabPressed: event => {
                        if (searchInput.inputMethodComposing)
                            return;
                        win.switchCategory(win.activeCategory - 1);
                        event.accepted = true;
                    }
                    Keys.onReturnPressed: event => {
                        if (searchInput.inputMethodComposing)
                            return;
                        win.copySelectedAndClose();
                        event.accepted = true;
                    }
                    Keys.onEnterPressed: event => {
                        if (searchInput.inputMethodComposing)
                            return;
                        win.copySelectedAndClose();
                        event.accepted = true;
                    }
                    Keys.onEscapePressed: event => {
                        if (searchInput.inputMethodComposing)
                            return;
                        ShellState.closePanels();
                        event.accepted = true;
                    }
                }

                // Clear query button (×, 32x32, r=8)
                Rectangle {
                    id: clearSearchBtn
                    visible: win.query.length > 0
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: 32
                    height: 32
                    radius: 8
                    color: clearSearchMa.pressed ? Theme.pressedSurface : (clearSearchMa.containsMouse ? Theme.hoverSurface : "transparent")

                    Behavior on color {
                        ColorAnimation {
                            duration: 100
                        }
                    }

                    LucideIcon {
                        anchors.centerIn: parent
                        name: "x"
                        size: 16
                        color: clearSearchMa.containsMouse ? Theme.fg : Theme.fgMuted
                    }

                    MouseArea {
                        id: clearSearchMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.clearSearch()
                    }
                }
            }

            // Close button (36x36, r=10)
            Rectangle {
                id: closeBtn
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 36
                height: 36
                radius: 10
                color: closeMa.pressed ? Theme.pressedSurface : (closeMa.containsMouse ? Theme.hoverSurface : "transparent")

                Behavior on color {
                    ColorAnimation {
                        duration: 100
                    }
                }

                LucideIcon {
                    anchors.centerIn: parent
                    name: "x"
                    size: 20
                    color: closeMa.containsMouse ? Theme.fg : Theme.fgMuted
                }

                MouseArea {
                    id: closeMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ShellState.closePanels()
                }
            }
        }

        // ============================================================
        // Body (y: 84..468): Left Collection (536x384) + Right Preview (248x384)
        // ============================================================
        Item {
            id: body
            anchors.top: header.bottom
            anchors.topMargin: 20
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            anchors.bottom: footerDivider.top
            anchors.bottomMargin: 18

            readonly property int previewWidth: Math.min(248, Math.max(200, Math.floor(width * 248 / 800)))

            // Left Pane: Category Tabs + Emoji Grid / No Matches
            Rectangle {
                id: collectionPane
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: previewPane.left
                anchors.rightMargin: 16
                radius: 14
                color: Theme.cardSurface
                border.width: 1
                border.color: Theme.cardBorder
                clip: true

                // Category Tab Strip (10 icon buttons, 44x36, r=9)
                Row {
                    id: categoryRow
                    anchors.top: parent.top
                    anchors.topMargin: 9
                    anchors.left: parent.left
                    anchors.leftMargin: 17
                    spacing: 6
                    height: 36

                    Repeater {
                        model: EmojiService.categories

                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool activeTab: !win.isSearching && win.activeCategory === modelData.id

                            width: 44
                            height: 36
                            radius: 9
                            color: activeTab ? Theme.bgControl : (catMa.pressed ? Theme.pressedSurface : (catMa.containsMouse ? Theme.hoverSurface : "transparent"))

                            Behavior on color {
                                ColorAnimation {
                                    duration: 110
                                }
                            }

                            LucideIcon {
                                anchors.centerIn: parent
                                name: modelData.icon
                                size: 20
                                color: activeTab ? Theme.accentSubtle : (catMa.containsMouse ? Theme.fg : Theme.fgMuted)
                            }

                            MouseArea {
                                id: catMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.switchCategory(modelData.id)
                            }
                        }
                    }
                }

                // Divider under category tabs (y: 54)
                Rectangle {
                    id: catDivider
                    anchors.top: categoryRow.bottom
                    anchors.topMargin: 9
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    height: 1
                    color: Theme.border
                }

                // Virtualized Scrollable Emoji Rows (visible when results exist)
                ListView {
                    id: emojiList
                    visible: win.hasResults
                    anchors.top: catDivider.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.topMargin: 2
                    anchors.bottomMargin: 8
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    cacheBuffer: 240
                    model: win.viewModel.rows

                    delegate: Item {
                        id: rowDelegate
                        required property var modelData
                        required property int index

                        width: emojiList.width
                        height: modelData.type === "header" ? 34 : 48

                        // Section header ("Recently used", "Smileys & emotion", "Search results" + "32 matches")
                        Item {
                            visible: modelData.type === "header"
                            anchors.fill: parent

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 22
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.verticalCenterOffset: 2
                                text: modelData.type === "header" ? modelData.title : ""
                                font.family: Theme.fontUi
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                color: Theme.fg
                            }

                            Text {
                                visible: modelData.type === "header" && modelData.countText.length > 0
                                anchors.right: parent.right
                                anchors.rightMargin: 22
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.verticalCenterOffset: 2
                                text: modelData.type === "header" ? modelData.countText : ""
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: Theme.fgMuted
                            }
                        }

                        // Emoji row (up to 10 cells of 46x46, r=10, spacing=4)
                        Row {
                            visible: modelData.type === "row"
                            anchors.left: parent.left
                            anchors.leftMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Repeater {
                                model: modelData.type === "row" ? modelData.items : []

                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    readonly property int flatIdx: rowDelegate.modelData.startFlatIndex + index
                                    readonly property bool isSelected: win.selectedFlatIndex === flatIdx

                                    width: 46
                                    height: 46
                                    radius: 10
                                    color: isSelected ? Theme.bgControl : (cellMa.pressed ? Theme.pressedSurface : (cellMa.containsMouse ? Theme.hoverSurface : "transparent"))
                                    border.width: isSelected ? 1.5 : 0
                                    border.color: isSelected ? Theme.focusRing : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.emoji
                                        font.family: "Noto Color Emoji"
                                        font.pixelSize: 28
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                    }

                                    MouseArea {
                                        id: cellMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            win.selectFlatIndex(flatIdx);
                                            searchInput.forceActiveFocus();
                                        }
                                        onDoubleClicked: {
                                            win.selectFlatIndex(flatIdx);
                                            win.copySelectedAndClose();
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Slim custom scrollbar thumb (matching Penpot 12 Browse / Animals)
                    Rectangle {
                        visible: emojiList.contentHeight > emojiList.height + 2
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        width: 4
                        radius: 2
                        color: Theme.scrollTrack
                        readonly property real trackTop: 6
                        readonly property real trackHeight: Math.max(24, emojiList.height - 12)
                        readonly property real ratio: Math.min(1.0, emojiList.height / Math.max(1, emojiList.contentHeight))
                        readonly property real maxY: Math.max(1, emojiList.contentHeight - emojiList.height)
                        readonly property real frac: Math.max(0.0, Math.min(1.0, emojiList.contentY / maxY))
                        height: Math.max(28, Math.round(trackHeight * ratio))
                        y: trackTop + Math.round((trackHeight - height) * frac)
                    }
                }

                // No matches state (Penpot 12 / Dark / No matches)
                Column {
                    id: noMatchView
                    visible: win.isSearching && !win.hasResults
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 24
                    spacing: 8
                    width: parent.width - 36

                    LucideIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: "search"
                        size: 36
                        color: Theme.fgMuted
                    }

                    Item {
                        width: 1
                        height: 6
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "No emoji found"
                        font.family: Theme.fontUi
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Check the spelling or try a different keyword."
                        font.family: Theme.fontUi
                        font.pixelSize: 13
                        font.weight: Font.Normal
                        color: Theme.fgMuted
                    }

                    Item {
                        width: 1
                        height: 12
                    }

                    Rectangle {
                        id: clearBtn
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 132
                        height: 38
                        radius: 10
                        color: clearResetMa.pressed ? Theme.pressedSurface : (clearResetMa.containsMouse ? Theme.blend(Theme.bgControl, Theme.fg, 0.08) : Theme.bgControl)

                        Behavior on color {
                            ColorAnimation {
                                duration: 100
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "Clear search"
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Theme.accentSubtle
                        }

                        MouseArea {
                            id: clearResetMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.clearSearch()
                        }
                    }
                }
            }

            // Right Pane: Selection / Preview (248x384, r=14)
            Rectangle {
                id: previewPane
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                width: body.previewWidth
                radius: 14
                color: Theme.cardSurface
                border.width: 1
                border.color: Theme.cardBorder

                // Selected emoji preview
                Item {
                    id: previewContent
                    visible: win.selectedEntry !== null
                    anchors.fill: parent

                    Text {
                        id: previewGlyph
                        anchors.top: parent.top
                        anchors.topMargin: 20
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 32
                        height: 176
                        text: win.selectedEntry ? win.selectedEntry.emoji : ""
                        font.family: "Noto Color Emoji"
                        font.pixelSize: 104
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    Column {
                        anchors.top: previewGlyph.bottom
                        anchors.topMargin: 4
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 6

                        Text {
                            width: parent.width
                            text: win.selectedEntry ? win.selectedEntry.name : ""
                            font.family: Theme.fontUi
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                            color: Theme.fg
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: win.selectedEntry ? win.selectedEntry.unicode : ""
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: Theme.accentSubtle
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: text.length > 0
                            width: parent.width
                            text: win.selectedEntry ? win.selectedEntry.keywordsDisplay : ""
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: Font.Normal
                            color: Theme.fgMuted
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: EmojiService.copyError.length > 0
                            width: parent.width
                            text: EmojiService.copyError
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            color: Theme.danger
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                        }
                    }

                    // Primary Action: Copy emoji (216x46, r=10, Theme.accent)
                    Rectangle {
                        id: copyBtn
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 16
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        height: 46
                        radius: 10
                        color: copyMa.pressed ? Theme.withAlpha(Theme.accent, 0.80) : (copyMa.containsMouse ? Theme.blend(Theme.accent, Theme.fg, 0.10) : Theme.accent)
                        opacity: EmojiService.copyInFlight ? 0.72 : 1.0

                        Behavior on color {
                            ColorAnimation {
                                duration: 100
                            }
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: 9

                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "copy"
                                size: 18
                                color: Theme.fgOnAccent
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Copy emoji"
                                font.family: Theme.fontUi
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                color: Theme.fgOnAccent
                            }
                        }

                        MouseArea {
                            id: copyMa
                            anchors.fill: parent
                            enabled: !EmojiService.copyInFlight && win.selectedEntry !== null
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.copySelectedAndClose()
                        }
                    }
                }

                // Empty preview state (Penpot 12 GUIDE: hide copy action when no results)
                Column {
                    id: emptyPreview
                    visible: win.selectedEntry === null
                    anchors.centerIn: parent
                    spacing: 14

                    LucideIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: "smile"
                        size: 46
                        color: Theme.fgMuted
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "No emoji selected"
                        font.family: Theme.fontUi
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        color: Theme.fgMuted
                    }
                }
            }
        }

        // ============================================================
        // Footer (y: 486..524): Divider + Keycap Shortcuts
        // ============================================================
        Rectangle {
            id: footerDivider
            anchors.bottom: footerBar.top
            anchors.bottomMargin: 11
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            height: 1
            color: Theme.border
        }

        Item {
            id: footerBar
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 12
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            height: 26

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 16

                ShortcutHint {
                    visible: win.hasResults
                    keyText: "← ↑ ↓ →"
                    keyWidth: 72
                    labelText: "Navigate"
                }

                ShortcutHint {
                    keyText: "Tab"
                    keyWidth: 38
                    labelText: "Category"
                }

                ShortcutHint {
                    visible: win.hasResults
                    keyText: "Enter"
                    keyWidth: 48
                    labelText: "Copy & close"
                }
            }

            ShortcutHint {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                keyText: "Esc"
                keyWidth: 38
                labelText: "Close"
            }
        }
    }

    component ShortcutHint: Row {
        id: hintRoot
        property string keyText: ""
        property string labelText: ""
        property int keyWidth: 38
        spacing: 8

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: hintRoot.keyWidth
            height: 24
            radius: 6
            color: Theme.bgElevated
            border.width: 1
            border.color: Theme.border

            Text {
                anchors.centerIn: parent
                text: hintRoot.keyText
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: Theme.fg
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: hintRoot.labelText
            font.family: Theme.fontUi
            font.pixelSize: 12
            font.weight: Font.Medium
            color: Theme.fgMuted
        }
    }
}
