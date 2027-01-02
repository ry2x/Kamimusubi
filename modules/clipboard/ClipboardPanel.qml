import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../core"
import "../../services"
import "../common"

// Penpot 09 / Clipboard (1040x656, r=20, Search + All/Text/Images filter + 340px List / 636px Preview + Footer + Recovery & Clear Modal)
PanelWindow {
    id: win

    property string query: ""
    property string typeFilter: "all" // "all" | "text" | "image"
    property string selectedId: ""
    property int selectedIndex: 0
    property bool confirmClear: false
    property int modalFocusIndex: 0 // 0 = Cancel (initial focus per Penpot 09), 1 = Clear history

    readonly property int totalCount: ClipboardService.items.length
    readonly property int imageCount: ClipboardService.items.filter(it => it.isImage).length
    readonly property int textCount: totalCount - imageCount
    readonly property bool hasActiveFilter: query.trim().length > 0 || typeFilter !== "all"

    readonly property var filteredItems: {
        const q = query.trim().toLowerCase();
        return ClipboardService.items.filter(it => {
            if (typeFilter === "text" && it.isImage)
                return false;
            if (typeFilter === "image" && !it.isImage)
                return false;
            if (q.length > 0) {
                const hay = (it.title + " " + it.subtitle + " " + it.preview).toLowerCase();
                if (hay.indexOf(q) < 0)
                    return false;
            }
            return true;
        });
    }

    readonly property var currentEntry: (selectedIndex >= 0 && selectedIndex < filteredItems.length) ? filteredItems[selectedIndex] : null

    readonly property string headerSubtitle: {
        if (!ClipboardService.available)
            return "History unavailable";
        if (ClipboardService.unverified)
            return "Last known: " + totalCount + (totalCount === 1 ? " item" : " items");
        if (hasActiveFilter) {
            const m = filteredItems.length;
            const n = totalCount;
            return m + (m === 1 ? " match" : " matches") + " · " + n + (n === 1 ? " item" : " items");
        }
        return totalCount + (totalCount === 1 ? " item · newest first" : " items · newest first");
    }

    readonly property string footerCountText: {
        if (!ClipboardService.available)
            return "";
        if (ClipboardService.unverified)
            return "Last known: " + totalCount + (totalCount === 1 ? " item" : " items");
        return filteredItems.length + " of " + totalCount + " shown";
    }

    function reconcileSelection() {
        const list = filteredItems;
        if (list.length === 0) {
            selectedIndex = 0;
            selectedId = "";
            ClipboardService.loadPreview(null);
            return;
        }
        // Penpot 09: Retain selected item ID across filter/refresh/failed-delete when still visible
        if (selectedId.length > 0) {
            for (let i = 0; i < list.length; i++) {
                if (list[i].id === selectedId) {
                    if (selectedIndex !== i)
                        selectedIndex = i;
                    ClipboardService.loadPreview(list[i]);
                    return;
                }
            }
        }
        const clamped = Math.max(0, Math.min(selectedIndex, list.length - 1));
        selectedIndex = clamped;
        selectedId = list[clamped].id;
        ClipboardService.loadPreview(list[clamped]);
    }

    function selectIndex(idx) {
        const list = filteredItems;
        if (list.length === 0)
            return;
        const clamped = Math.max(0, Math.min(idx, list.length - 1));
        selectedIndex = clamped;
        selectedId = list[clamped].id;
        ClipboardService.clearDeleteError();
        ClipboardService.loadPreview(list[clamped]);
        clipList.positionViewAtIndex(clamped, ListView.Contain);
        textPreviewFlick.contentY = 0;
    }

    function openClearModal() {
        if (totalCount === 0 || ClipboardService.busy || ClipboardService.unverified || !ClipboardService.available)
            return;
        ClipboardService.clearClearError();
        modalFocusIndex = 0; // Initial focus on Cancel
        confirmClear = true;
        modalKeyHandler.forceActiveFocus();
    }

    function closeClearModal() {
        confirmClear = false;
        ClipboardService.clearClearError();
        searchInput.forceActiveFocus();
    }

    onFilteredItemsChanged: reconcileSelection()

    Connections {
        target: ClipboardService
        function onClearSucceeded() {
            win.closeClearModal();
        }
    }

    Component.onCompleted: {
        ClipboardService.refresh();
        searchInput.forceActiveFocus();
    }

    WlrLayershell.namespace: "kamimusubi-clipboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    HyprlandFocusGrab {
        active: true
        windows: ShellState.focusGrabWindows([win])
        onCleared: ShellState.closePanels()
    }

    implicitWidth: Math.min(1040, screen ? screen.width - 80 : 1040)
    implicitHeight: Math.min(656, screen ? screen.height - 80 : 656)
    exclusiveZone: 0
    color: "transparent"

    Rectangle {
        id: outerPanel
        anchors.fill: parent
        radius: 20
        color: Theme.panelSurface
        border.width: Theme.windowBorderWidth
        border.color: Theme.windowBorder

        readonly property int bodyWidth: width - 48
        readonly property int listPaneWidth: Math.min(340, Math.floor(bodyWidth * 340 / 992))

        // Header (y: 20..76)
        Item {
            id: header
            x: 24
            y: 17
            width: parent.width - 48
            height: 60

            Rectangle {
                id: headerIcon
                x: 0
                y: 7
                width: 36
                height: 36
                radius: 10
                color: Theme.activeSurface

                LucideIcon {
                    anchors.centerIn: parent
                    name: "clipboard-list"
                    size: 20
                    color: Theme.accentSubtle
                }
            }

            Text {
                x: 48
                y: 0
                width: parent.width - 100
                text: "Clipboard"
                font.family: Theme.fontUi
                font.pixelSize: 24
                font.weight: Font.DemiBold
                color: Theme.fg
                elide: Text.ElideRight
            }

            Text {
                x: 48
                y: 37
                width: parent.width - 100
                text: win.headerSubtitle
                font.family: Theme.fontUi
                font.pixelSize: 12
                color: Theme.fgMuted
                elide: Text.ElideRight
            }

            IconButton {
                anchors.right: parent.right
                y: 3
                width: 36
                height: 36
                radius: 10
                iconName: "x"
                iconSize: 18
                baseColor: "transparent"
                onClicked: ShellState.closePanels()
            }
        }

        // Toolbar (y: 92, h: 40): Search + Segmented Type Filter + Clear all
        Item {
            id: toolbar
            x: 24
            y: 92
            width: parent.width - 48
            height: 40

            // Search input (480px at full 1040 width)
            Rectangle {
                id: searchBox
                anchors.left: parent.left
                anchors.right: filterGroup.left
                anchors.rightMargin: 16
                height: 40
                radius: 10
                color: Theme.cardSurface
                border.width: searchInput.activeFocus ? 1.5 : 1
                border.color: searchInput.activeFocus ? Theme.focusRing : Theme.cardBorder

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.IBeamCursor
                    onPressed: mouse => {
                        if (!win.confirmClear)
                            searchInput.forceActiveFocus();
                        mouse.accepted = false;
                    }
                }

                LucideIcon {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    name: "search"
                    size: 18
                    color: Theme.fgMuted
                }

                TextInput {
                    id: searchInput
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: clearQueryBtn.visible ? clearQueryBtn.left : parent.right
                    anchors.leftMargin: 40
                    anchors.rightMargin: clearQueryBtn.visible ? 6 : 12
                    text: win.query
                    onTextChanged: win.query = text
                    font.family: Theme.fontJp
                    font.pixelSize: 13
                    color: Theme.fg
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.fgOnAccent
                    clip: true

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        visible: searchInput.text.length === 0 && !searchInput.inputMethodComposing
                        text: "Search clipboard history"
                        font.family: Theme.fontJp
                        font.pixelSize: 13
                        color: Theme.fgMuted
                        elide: Text.ElideRight
                    }

                    // Penpot 09 Rule 02 & 03: IME preedit takes precedence over navigation/copy/close
                    Keys.onUpPressed: event => {
                        if (searchInput.inputMethodComposing) {
                            event.accepted = false;
                            return;
                        }
                        if (win.confirmClear)
                            return;
                        if (win.filteredItems.length > 0)
                            win.selectIndex((win.selectedIndex - 1 + win.filteredItems.length) % win.filteredItems.length);
                    }
                    Keys.onDownPressed: event => {
                        if (searchInput.inputMethodComposing) {
                            event.accepted = false;
                            return;
                        }
                        if (win.confirmClear)
                            return;
                        if (win.filteredItems.length > 0)
                            win.selectIndex((win.selectedIndex + 1) % win.filteredItems.length);
                    }
                    Keys.onReturnPressed: event => {
                        if (searchInput.inputMethodComposing) {
                            event.accepted = false;
                            return;
                        }
                        if (win.confirmClear)
                            return;
                        if (win.currentEntry)
                            ClipboardService.copyEntry(win.currentEntry);
                    }
                    Keys.onEnterPressed: event => {
                        if (searchInput.inputMethodComposing) {
                            event.accepted = false;
                            return;
                        }
                        if (win.confirmClear)
                            return;
                        if (win.currentEntry)
                            ClipboardService.copyEntry(win.currentEntry);
                    }
                    Keys.onEscapePressed: event => {
                        if (searchInput.inputMethodComposing) {
                            event.accepted = false;
                            return;
                        }
                        if (win.confirmClear)
                            win.closeClearModal();
                        else
                            ShellState.closePanels();
                    }
                }

                IconButton {
                    id: clearQueryBtn
                    visible: win.query.length > 0
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: 26
                    radius: 7
                    iconName: "x"
                    iconSize: 14
                    baseColor: "transparent"
                    onClicked: {
                        win.query = "";
                        searchInput.forceActiveFocus();
                    }
                }
            }

            // Segmented Type Filter (316px: All 88 + Text 108 + Images 120)
            Rectangle {
                id: filterGroup
                anchors.right: clearBtn.left
                anchors.rightMargin: 16
                width: 316
                height: 40
                radius: 10
                color: Theme.cardSurface
                border.width: 1
                border.color: Theme.cardBorder

                readonly property int activePillX: win.typeFilter === "all" ? 3 : (win.typeFilter === "text" ? 91 : 199)
                readonly property int activePillW: win.typeFilter === "all" ? 82 : (win.typeFilter === "text" ? 102 : 114)

                Rectangle {
                    id: activePill
                    y: 3
                    x: filterGroup.activePillX
                    width: filterGroup.activePillW
                    height: 34
                    radius: 8
                    color: Theme.activeSurface

                    Behavior on x {
                        NumberAnimation {
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on width {
                        NumberAnimation {
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                Row {
                    anchors.fill: parent

                    Repeater {
                        model: [
                            {
                                id: "all",
                                w: 88,
                                label: "All  " + win.totalCount
                            },
                            {
                                id: "text",
                                w: 108,
                                label: "Text  " + win.textCount
                            },
                            {
                                id: "image",
                                w: 120,
                                label: "Images  " + win.imageCount
                            }
                        ]

                        delegate: Item {
                            required property var modelData
                            readonly property bool selected: win.typeFilter === modelData.id

                            width: modelData.w
                            height: 40

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 3
                                radius: 8
                                color: (!parent.selected && fMa.containsMouse) ? Theme.hoverSurface : "transparent"
                                Behavior on color {
                                    ColorAnimation {
                                        duration: 90
                                    }
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                font.weight: selected ? Font.DemiBold : Font.Normal
                                color: selected ? Theme.accentSubtle : Theme.fgMuted
                            }

                            MouseArea {
                                id: fMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    win.typeFilter = modelData.id;
                                    searchInput.forceActiveFocus();
                                }
                            }
                        }
                    }
                }
            }

            // Clear all button (164px)
            Rectangle {
                id: clearBtn
                readonly property bool enabledState: win.totalCount > 0 && !ClipboardService.busy && !ClipboardService.unverified && ClipboardService.available

                anchors.right: parent.right
                width: 164
                height: 40
                radius: 10
                color: (enabledState && clearMa.containsMouse) ? Theme.withAlpha(Theme.danger, 0.2) : Theme.cardSurface
                border.width: 1
                border.color: (enabledState && clearMa.containsMouse) ? Theme.withAlpha(Theme.danger, 0.55) : Theme.cardBorder
                opacity: enabledState ? 1.0 : 0.45

                Behavior on color {
                    ColorAnimation {
                        duration: 100
                    }
                }

                LucideIcon {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    name: "trash-2"
                    size: 18
                    color: (clearBtn.enabledState && clearMa.containsMouse) ? Theme.criticalFg : Theme.fgMuted
                }

                Text {
                    x: 38
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Clear all"
                    font.family: Theme.fontUi
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: (clearBtn.enabledState && clearMa.containsMouse) ? Theme.criticalFg : Theme.fgMuted
                }

                MouseArea {
                    id: clearMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: clearBtn.enabledState
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.openClearModal()
                }
            }
        }

        // Main Split Area (y: 152, h: 424 at 656px total height)
        Item {
            id: splitArea
            x: 24
            y: 152
            width: parent.width - 48
            height: parent.height - 152 - 80

            // Left History List Pane (340x424, r=14, 1px border)
            Rectangle {
                id: listPane
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: outerPanel.listPaneWidth
                radius: 14
                color: Theme.cardSurface
                border.width: 1
                border.color: Theme.cardBorder
                clip: true

                // Always-layered shared rounded mask for 36x36 image thumbnails (zero off-screen blanking)
                Rectangle {
                    id: listThumbMask
                    width: 36
                    height: 36
                    radius: 8
                    color: "#ffffff"
                    visible: false
                    layer.enabled: true
                }

                // Empty / No matches / Unavailable state (exact Penpot 09 copy & recovery buttons)
                Column {
                    visible: !ClipboardService.available || win.filteredItems.length === 0
                    anchors.centerIn: parent
                    width: parent.width - 48
                    spacing: 10

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: !ClipboardService.available ? "Could not load history" : (win.totalCount === 0 ? "Your history is empty" : "No matches")
                        font.family: Theme.fontUi
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: !ClipboardService.available ? "Try again to load your saved items." : (win.totalCount === 0 ? "Copied text and images will appear here." : "Try another word or clear the search.")
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        color: Theme.fgMuted
                    }

                    Rectangle {
                        visible: !ClipboardService.available || (win.totalCount > 0 && win.filteredItems.length === 0)
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 124
                        height: 36
                        radius: 10
                        color: emptyActMa.containsMouse ? Theme.hoverSurface : Theme.bgElevated
                        border.width: 1
                        border.color: Theme.border

                        Text {
                            anchors.centerIn: parent
                            text: !ClipboardService.available ? "Try again" : "Clear search"
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: Theme.fgMuted
                        }

                        MouseArea {
                            id: emptyActMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!ClipboardService.available) {
                                    ClipboardService.refresh();
                                } else {
                                    win.query = "";
                                    win.typeFilter = "all";
                                    searchInput.forceActiveFocus();
                                }
                            }
                        }
                    }
                }

                ListView {
                    id: clipList
                    visible: ClipboardService.available && win.filteredItems.length > 0
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 6
                    clip: true
                    model: win.filteredItems
                    currentIndex: win.selectedIndex
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        id: itemRow
                        required property var modelData
                        required property int index

                        readonly property bool selected: index === win.selectedIndex
                        readonly property string thumbUrl: {
                            const _rev = ClipboardService.thumbRevision;
                            return modelData.isImage ? ClipboardService.thumbUrlFor(modelData.id) : "";
                        }

                        width: clipList.width
                        height: 62
                        radius: 10
                        color: selected ? Theme.activeSurface : (rowMa.containsMouse ? Theme.hoverSurface : "transparent")
                        border.width: selected ? 1 : 0
                        border.color: selected ? Theme.focusRing : "transparent"

                        Behavior on color {
                            ColorAnimation {
                                duration: 90
                            }
                        }

                        // Penpot 09: Selected leading accent mark (x:0, y:13, 2x36, r:1, accent)
                        Rectangle {
                            visible: itemRow.selected
                            x: 0
                            y: 13
                            width: 2
                            height: 36
                            radius: 1
                            color: Theme.accent
                        }

                        // Text Icon Badge (32x32, r:9)
                        Rectangle {
                            visible: !modelData.isImage
                            x: 10
                            y: 15
                            width: 32
                            height: 32
                            radius: 9
                            color: itemRow.selected ? Theme.bgCard : Theme.bgElevated

                            LucideIcon {
                                anchors.centerIn: parent
                                name: "file-text"
                                size: 18
                                color: itemRow.selected ? Theme.accentSubtle : Theme.fgMuted
                            }
                        }

                        // Image Thumbnail (36x36, r:8 with MultiEffect rounded mask)
                        Item {
                            id: imgThumbClip
                            visible: modelData.isImage
                            x: 10
                            y: 13
                            width: 36
                            height: 36
                            clip: true
                            layer.enabled: modelData.isImage
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: listThumbMask
                                maskThresholdMin: 0.5
                                maskSpreadAtMin: 1.0
                            }

                            Rectangle {
                                anchors.fill: parent
                                color: itemRow.selected ? Theme.bgCard : Theme.bgElevated

                                LucideIcon {
                                    visible: thumbImg.status !== Image.Ready
                                    anchors.centerIn: parent
                                    name: "image"
                                    size: 16
                                    color: itemRow.selected ? Theme.accentSubtle : Theme.fgMuted
                                }
                            }

                            Image {
                                id: thumbImg
                                anchors.fill: parent
                                source: itemRow.thumbUrl
                                fillMode: Image.PreserveAspectCrop
                                sourceSize: Qt.size(72, 72)
                                asynchronous: true
                                smooth: true
                            }
                        }

                        // First line / Title (x:56, y:9, 13px Medium)
                        Text {
                            x: 56
                            y: 9
                            width: Math.max(0, itemRow.width - 56 - 14)
                            text: modelData.title
                            elide: Text.ElideRight
                            font.family: Theme.fontJp
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: Theme.fg
                        }

                        // Excerpt / Metadata (x:56, y:34, 11.5px Regular)
                        Text {
                            x: 56
                            y: 34
                            width: Math.max(0, itemRow.width - 56 - 14)
                            text: modelData.subtitle
                            elide: Text.ElideRight
                            font.family: Theme.fontJp
                            font.pixelSize: 12
                            color: Theme.fgMuted
                        }

                        MouseArea {
                            id: rowMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            // Penpot 09 Rule 02: Click selects & updates preview; Copy/Enter copies
                            onClicked: {
                                win.selectIndex(index);
                                searchInput.forceActiveFocus();
                            }
                            onDoubleClicked: {
                                win.selectIndex(index);
                                ClipboardService.copyEntry(modelData);
                            }
                        }
                    }
                }

                // Subtle 3px vertical scroll indicator on left list
                Rectangle {
                    readonly property bool overflow: clipList.visible && clipList.contentHeight > clipList.height + 1
                    readonly property real trackH: Math.max(40, listPane.height - 24)
                    readonly property real thumbH: Math.max(28, Math.min(trackH, Math.round(trackH * clipList.visibleArea.heightRatio)))
                    readonly property real scrollFrac: {
                        const maxY = Math.max(1, clipList.contentHeight - clipList.height);
                        return Math.max(0, Math.min(1, clipList.contentY / maxY));
                    }

                    visible: overflow
                    anchors.right: parent.right
                    anchors.rightMargin: 3
                    y: 12 + Math.round(scrollFrac * Math.max(0, trackH - thumbH))
                    width: 3
                    height: thumbH
                    radius: 1.5
                    color: Theme.withAlpha(Theme.fgMuted, 0.5)
                }
            }

            // Right Detail Preview Pane (636x424, r=14, 1px border)
            Rectangle {
                id: previewPane
                anchors.left: listPane.right
                anchors.leftMargin: 16
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                radius: 14
                color: Theme.cardSurface
                border.width: 1
                border.color: Theme.cardBorder

                // Empty / Unavailable right state
                Column {
                    visible: !ClipboardService.available || !win.currentEntry
                    anchors.centerIn: parent
                    width: parent.width - 56
                    spacing: 8

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: !ClipboardService.available ? "History is unavailable" : "Select an item"
                        font.family: Theme.fontUi
                        font.pixelSize: 17
                        font.weight: Font.Medium
                        color: Theme.fg
                    }

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: !ClipboardService.available ? "Your clipboard history could not be loaded." : "Its full content will appear here."
                        font.family: Theme.fontUi
                        font.pixelSize: 13
                        color: Theme.fgMuted
                    }
                }

                // Active Item Preview
                Item {
                    visible: ClipboardService.available && !!win.currentEntry
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 20
                    anchors.topMargin: 16
                    anchors.bottomMargin: 16

                    readonly property bool hasCopyErr: ClipboardService.copyError.length > 0
                    readonly property bool hasDelErr: ClipboardService.deleteError.length > 0
                    readonly property bool isUnverified: ClipboardService.unverified
                    readonly property bool hasBanner: hasCopyErr || hasDelErr || isUnverified
                    readonly property bool actionsDisabled: ClipboardService.busy || isUnverified || !ClipboardService.available

                    // Preview Header
                    Item {
                        id: previewHeader
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 46

                        Rectangle {
                            x: 0
                            y: 2
                            width: 32
                            height: 32
                            radius: 9
                            color: Theme.activeSurface

                            LucideIcon {
                                anchors.centerIn: parent
                                name: (win.currentEntry && win.currentEntry.isImage) ? "image" : "type"
                                size: 18
                                color: Theme.accentSubtle
                            }
                        }

                        Text {
                            x: 44
                            y: -2
                            width: parent.width - 96
                            text: (win.currentEntry && win.currentEntry.isImage) ? "Image" : "Text"
                            font.family: Theme.fontUi
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }

                        Text {
                            x: 44
                            y: 23
                            width: parent.width - 96
                            text: {
                                if (!win.currentEntry)
                                    return "";
                                if (win.currentEntry.isImage)
                                    return win.currentEntry.metaLabel;
                                if (ClipboardService.previewByteLength > 0)
                                    return "Plain text · " + ClipboardService.formatBytes(ClipboardService.previewByteLength);
                                return "Plain text";
                            }
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            color: Theme.fgMuted
                            elide: Text.ElideRight
                        }

                        // Top-right individual delete button (Penpot 09: 36x36 trash-2)
                        Rectangle {
                            id: deleteItemBtn
                            readonly property bool enabledState: !!win.currentEntry && !parent.parent.actionsDisabled

                            anchors.right: parent.right
                            y: 0
                            width: 36
                            height: 36
                            radius: 10
                            color: (enabledState && delBtnMa.containsMouse) ? Theme.withAlpha(Theme.danger, 0.2) : "transparent"
                            opacity: enabledState ? 1.0 : 0.4

                            Behavior on color {
                                ColorAnimation {
                                    duration: 100
                                }
                            }

                            LucideIcon {
                                anchors.centerIn: parent
                                name: "trash-2"
                                size: 18
                                color: (deleteItemBtn.enabledState && delBtnMa.containsMouse) ? Theme.criticalFg : Theme.fgMuted
                            }

                            MouseArea {
                                id: delBtnMa
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: deleteItemBtn.enabledState
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (win.currentEntry)
                                        ClipboardService.deleteEntry(win.currentEntry);
                                }
                            }
                        }
                    }

                    // Preview Body (Text scroll viewport OR Image stage + dimensions)
                    Item {
                        id: previewBody
                        anchors.top: previewHeader.bottom
                        anchors.topMargin: 14
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: statusBanner.visible ? statusBanner.top : previewDivider.top
                        anchors.bottomMargin: 14

                        // Full Text Preview
                        Flickable {
                            id: textPreviewFlick
                            visible: !!(win.currentEntry && !win.currentEntry.isImage)
                            anchors.fill: parent
                            contentWidth: width - 12
                            contentHeight: previewTextItem.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            Text {
                                id: previewTextItem
                                width: textPreviewFlick.width - 12
                                text: ClipboardService.previewText.length > 0 ? ClipboardService.previewText : (win.currentEntry ? win.currentEntry.preview : "")
                                wrapMode: Text.Wrap
                                lineHeight: 1.35
                                font.family: Theme.fontJp
                                font.pixelSize: 14
                                color: Theme.fg
                            }
                        }

                        // Subtle 3px scroll indicator for long text
                        Rectangle {
                            readonly property bool overflow: textPreviewFlick.visible && textPreviewFlick.contentHeight > textPreviewFlick.height + 1
                            readonly property real trackH: Math.max(30, previewBody.height - 8)
                            readonly property real thumbH: Math.max(28, Math.min(trackH, Math.round(trackH * textPreviewFlick.visibleArea.heightRatio)))
                            readonly property real scrollFrac: {
                                const maxY = Math.max(1, textPreviewFlick.contentHeight - textPreviewFlick.height);
                                return Math.max(0, Math.min(1, textPreviewFlick.contentY / maxY));
                            }

                            visible: overflow
                            anchors.right: parent.right
                            y: 4 + Math.round(scrollFrac * Math.max(0, trackH - thumbH))
                            width: 3
                            height: thumbH
                            radius: 1.5
                            color: Theme.withAlpha(Theme.fgMuted, 0.5)
                        }

                        // Image Preview Stage + Dimensions Caption
                        Item {
                            visible: !!(win.currentEntry && win.currentEntry.isImage)
                            anchors.fill: parent

                            Rectangle {
                                id: imageStage
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: dimCaption.visible ? dimCaption.top : parent.bottom
                                anchors.bottomMargin: dimCaption.visible ? 10 : 0
                                radius: 10
                                color: Theme.withAlpha(Theme.bgPanel, 0.55)
                                clip: true

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    source: ClipboardService.previewImagePath
                                    fillMode: Image.PreserveAspectFit
                                    sourceSize: Qt.size(1200, 900)
                                    cache: false
                                    asynchronous: true
                                    smooth: true
                                }

                                Text {
                                    visible: ClipboardService.previewLoading && ClipboardService.previewImagePath.length === 0
                                    anchors.centerIn: parent
                                    text: "Loading preview..."
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    color: Theme.fgMuted
                                }
                            }

                            Text {
                                id: dimCaption
                                visible: !!(win.currentEntry && win.currentEntry.dimensions)
                                anchors.left: parent.left
                                anchors.bottom: parent.bottom
                                text: win.currentEntry ? win.currentEntry.dimensions : ""
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                color: Theme.fgMuted
                            }
                        }
                    }

                    // Inline Recovery / Error Banner (Copy failed / Delete failed / Removal result unavailable)
                    Rectangle {
                        id: statusBanner
                        visible: parent.hasBanner
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: previewDivider.top
                        anchors.bottomMargin: 12
                        height: bannerCol.implicitHeight + 20
                        radius: 10
                        color: Theme.withAlpha(Theme.danger, 0.14)
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.danger, 0.42)

                        Column {
                            id: bannerCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 8

                            Row {
                                width: parent.width
                                spacing: 10

                                LucideIcon {
                                    y: 2
                                    name: "alert-circle"
                                    size: 16
                                    color: Theme.criticalFg
                                }

                                Text {
                                    width: parent.width - 26
                                    wrapMode: Text.WordWrap
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: Theme.criticalFg
                                    text: {
                                        if (ClipboardService.unverified)
                                            return "Could not verify the history update.\nShowing the last confirmed list.";
                                        if (ClipboardService.deleteError.length > 0)
                                            return ClipboardService.deleteError + (ClipboardService.deleteErrorDetail ? ("\n" + ClipboardService.deleteErrorDetail) : "");
                                        return ClipboardService.copyError;
                                    }
                                }
                            }

                            // Recovery buttons for Delete failed OR Unverified state
                            Row {
                                visible: ClipboardService.unverified || ClipboardService.deleteError.length > 0
                                anchors.right: parent.right
                                spacing: 8

                                Rectangle {
                                    width: ClipboardService.unverified ? 132 : 112
                                    height: 30
                                    radius: 8
                                    color: recPrimaryMa.containsMouse ? Theme.hoverSurface : Theme.bgElevated
                                    border.width: 1
                                    border.color: Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: ClipboardService.unverified ? "Refresh history" : "Retry delete"
                                        font.family: Theme.fontUi
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        color: Theme.fg
                                    }

                                    MouseArea {
                                        id: recPrimaryMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (ClipboardService.unverified) {
                                                // Penpot 09: Only re-fetch, never resend delete
                                                ClipboardService.refreshVerify();
                                            } else if (win.currentEntry) {
                                                ClipboardService.deleteEntry(win.currentEntry);
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: 76
                                    height: 30
                                    radius: 8
                                    color: recSecMa.containsMouse ? Theme.hoverSurface : "transparent"
                                    border.width: 1
                                    border.color: Theme.border

                                    Text {
                                        anchors.centerIn: parent
                                        text: ClipboardService.unverified ? "Close" : "Cancel"
                                        font.family: Theme.fontUi
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        color: Theme.fgMuted
                                    }

                                    MouseArea {
                                        id: recSecMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (ClipboardService.unverified)
                                                ShellState.closePanels();
                                            else
                                                ClipboardService.clearDeleteError();
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Action Divider
                    Rectangle {
                        id: previewDivider
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: previewFooter.top
                        anchors.bottomMargin: 14
                        height: 1
                        color: Theme.border
                    }

                    // Preview Footer ("Enter to copy" + Copy / Retry copy button)
                    Item {
                        id: previewFooter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 40

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: ClipboardService.unverified ? "Refresh to verify history" : "Enter to copy"
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            color: Theme.fgMuted
                        }

                        Rectangle {
                            id: copyBtn
                            readonly property bool enabledState: !!win.currentEntry && !ClipboardService.busy && !ClipboardService.unverified && ClipboardService.available

                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: 152
                            height: 40
                            radius: 10
                            color: enabledState ? (copyMa.containsMouse ? Theme.blend(Theme.accent, Theme.fg, 0.12) : Theme.accent) : Theme.bgElevated
                            opacity: enabledState ? 1.0 : 0.45

                            Behavior on color {
                                ColorAnimation {
                                    duration: 100
                                }
                            }

                            LucideIcon {
                                x: 14
                                anchors.verticalCenter: parent.verticalCenter
                                name: "copy"
                                size: 18
                                color: Theme.fgOnAccent
                            }

                            Text {
                                x: 42
                                anchors.verticalCenter: parent.verticalCenter
                                text: ClipboardService.copyError.length > 0 ? "Retry copy" : "Copy"
                                font.family: Theme.fontUi
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: Theme.fgOnAccent
                            }

                            MouseArea {
                                id: copyMa
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: copyBtn.enabledState
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (win.currentEntry)
                                        ClipboardService.copyEntry(win.currentEntry);
                                }
                            }
                        }
                    }
                }
            }
        }

        // Bottom Footer Divider (y: height - 60)
        Rectangle {
            x: 24
            anchors.bottom: footerBar.top
            anchors.bottomMargin: 12
            width: parent.width - 48
            height: 1
            color: Theme.border
        }

        // Bottom Shortcut Footer (Penpot 09: context-aware shortcuts + shown count)
        Item {
            id: footerBar
            x: 24
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 18
            width: parent.width - 48
            height: 28

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 32

                Text {
                    text: win.confirmClear ? "Tab  Move focus" : (ClipboardService.unverified ? "Last saved view" : "↑ ↓  Select")
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }

                Text {
                    text: win.confirmClear ? "Enter  Focused button" : (ClipboardService.unverified ? "Refresh to verify history" : "Enter  Copy & close")
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }

                Text {
                    text: win.confirmClear ? "Esc  Cancel" : "Esc  Close"
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: win.footerCountText
                font.family: Theme.fontUi
                font.pixelSize: 12
                color: Theme.fgMuted
            }
        }

        // Penpot 09: Centered Clear History Confirmation Modal (82% confirmSurface, Cancel initial focus)
        Rectangle {
            id: modalBackdrop
            visible: win.confirmClear
            anchors.fill: parent
            radius: outerPanel.radius
            color: Qt.rgba(0, 0, 0, 0.48)
            z: 20

            MouseArea {
                anchors.fill: parent
                onClicked: win.closeClearModal()
            }

            // Dedicated modal keyboard handler (Tab toggles focus, Enter activates focused, Esc closes modal only)
            Item {
                id: modalKeyHandler
                focus: win.confirmClear
                Keys.onTabPressed: event => {
                    win.modalFocusIndex = win.modalFocusIndex === 0 ? 1 : 0;
                    event.accepted = true;
                }
                Keys.onBacktabPressed: event => {
                    win.modalFocusIndex = win.modalFocusIndex === 0 ? 1 : 0;
                    event.accepted = true;
                }
                Keys.onLeftPressed: event => {
                    win.modalFocusIndex = 0;
                    event.accepted = true;
                }
                Keys.onRightPressed: event => {
                    win.modalFocusIndex = 1;
                    event.accepted = true;
                }
                Keys.onReturnPressed: event => {
                    if (win.modalFocusIndex === 0)
                        win.closeClearModal();
                    else
                        ClipboardService.clearAll();
                    event.accepted = true;
                }
                Keys.onEnterPressed: event => {
                    if (win.modalFocusIndex === 0)
                        win.closeClearModal();
                    else
                        ClipboardService.clearAll();
                    event.accepted = true;
                }
                Keys.onEscapePressed: event => {
                    win.closeClearModal();
                    event.accepted = true;
                }
            }

            Rectangle {
                id: modalCard
                anchors.centerIn: parent
                width: 440
                height: modalCol.implicitHeight + 48
                radius: 18
                color: Theme.confirmSurface
                border.width: Theme.windowBorderWidth
                border.color: Theme.windowBorder

                MouseArea {
                    anchors.fill: parent
                    // Absorb clicks inside modal card so backdrop doesn't dismiss
                }

                Column {
                    id: modalCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 24
                    spacing: 14

                    Rectangle {
                        width: 40
                        height: 40
                        radius: 10
                        color: Theme.withAlpha(Theme.danger, 0.18)
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.danger, 0.35)

                        LucideIcon {
                            anchors.centerIn: parent
                            name: "trash-2"
                            size: 20
                            color: Theme.criticalFg
                        }
                    }

                    Text {
                        width: parent.width
                        text: "Clear clipboard history?"
                        font.family: Theme.fontUi
                        font.pixelSize: 20
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        lineHeight: 1.35
                        text: "Remove all " + win.totalCount + (win.totalCount === 1 ? " saved item." : " saved items.") + "\nYour current clipboard is kept."
                        font.family: Theme.fontUi
                        font.pixelSize: 14
                        color: Theme.fgMuted
                    }

                    // Inline Clear Failed Error Box
                    Rectangle {
                        visible: ClipboardService.clearError.length > 0
                        width: parent.width
                        height: clearErrRow.implicitHeight + 18
                        radius: 10
                        color: Theme.withAlpha(Theme.danger, 0.14)
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.danger, 0.42)

                        Row {
                            id: clearErrRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.margins: 10
                            spacing: 10

                            LucideIcon {
                                y: 2
                                name: "alert-circle"
                                size: 16
                                color: Theme.criticalFg
                            }

                            Text {
                                width: parent.width - 26
                                wrapMode: Text.WordWrap
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: Theme.criticalFg
                                text: ClipboardService.clearError + (ClipboardService.clearErrorDetail ? ("\n" + ClipboardService.clearErrorDetail) : "")
                            }
                        }
                    }

                    // Modal Action Buttons (Cancel + Clear history / Retry clear)
                    Row {
                        anchors.right: parent.right
                        spacing: 12

                        Rectangle {
                            width: 100
                            height: 40
                            radius: 10
                            color: modalCancelMa.containsMouse ? Theme.hoverSurface : Theme.bgElevated
                            border.width: win.modalFocusIndex === 0 ? 1.5 : 1
                            border.color: win.modalFocusIndex === 0 ? Theme.focusRing : Theme.cardBorder

                            Text {
                                anchors.centerIn: parent
                                text: "Cancel"
                                font.family: Theme.fontUi
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: Theme.fg
                            }

                            MouseArea {
                                id: modalCancelMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.closeClearModal()
                            }
                        }

                        Rectangle {
                            width: 126
                            height: 40
                            radius: 10
                            color: modalConfirmMa.containsMouse ? Theme.blend(Theme.criticalFg, Theme.fg, 0.1) : Theme.criticalFg
                            border.width: win.modalFocusIndex === 1 ? 1.5 : 0
                            border.color: Theme.fg
                            opacity: ClipboardService.clearInFlight ? 0.6 : 1.0

                            Text {
                                anchors.centerIn: parent
                                text: ClipboardService.clearError.length > 0 ? "Retry clear" : "Clear history"
                                font.family: Theme.fontUi
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.bgPanel
                            }

                            MouseArea {
                                id: modalConfirmMa
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !ClipboardService.clearInFlight
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ClipboardService.clearAll()
                            }
                        }
                    }
                }
            }
        }
    }
}
