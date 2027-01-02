import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../core"
import "../../services"
import "../common"

// Penpot 03 / Wallpaper Dark + Rystal-shell Revolver Coverflow Animation
PanelWindow {
    id: win

    property string query: ""
    // Unbounded revolver index so wrapping N-1 <-> 0 spins smoothly in the pressed direction
    property int virtualIndex: 0
    property real flowPos: 0.0
    property real entranceProgress: 0.0
    property bool animateFlow: false
    property real _lastWheelMs: 0

    property string _selectedId: ""
    property string _preSearchId: ""
    property int _preSearchIndex: 0
    property bool _reloadingPreview: false
    property bool _userNavigated: false
    property bool _syncedToApplied: false
    property string _confirmRemoveId: ""
    property bool transitionPopupOpen: false
    property string transitionQuery: ""
    property bool addPopupOpen: false

    onTransitionPopupOpenChanged: {
        if (transitionPopupOpen) {
            _confirmRemoveId = "";
            if (addPopupOpen)
                addPopupOpen = false;
            transitionQuery = "";
            transSearchInput.text = "";
            transOptFlick.contentY = 0;
            Qt.callLater(() => {
                transSearchInput.forceActiveFocus();
            });
        } else {
            transitionQuery = "";
            transSearchInput.text = "";
            if (!addPopupOpen)
                panelRoot.forceActiveFocus();
        }
    }

    onAddPopupOpenChanged: {
        if (addPopupOpen) {
            _confirmRemoveId = "";
            if (transitionPopupOpen)
                transitionPopupOpen = false;
        } else {
            if (!transitionPopupOpen)
                panelRoot.forceActiveFocus();
        }
    }

    readonly property var transitionOptions: {
        const list = [
            {
                id: "random",
                label: "Random",
                group: "Auto"
            },
            {
                id: "none",
                label: "Instant (Off)",
                group: "Auto"
            }
        ];
        if (WallpaperService.drawingAvailable) {
            list.push({
                id: "drawing",
                label: "Drawing",
                group: "Studio"
            });
            list.push({
                id: "drawing-rainbow",
                label: "Drawing (Rainbow)",
                group: "Studio"
            });
        }
        return list.concat([
            {
                id: "photo-cutout",
                label: "Photo cutout",
                group: "Studio"
            },
            {
                id: "slat-turn",
                label: "Slat turn",
                group: "Studio"
            },
            {
                id: "crop-relay",
                label: "Crop relay",
                group: "Studio"
            },
            {
                id: "sunlit-arcade",
                label: "Sunlit arcade",
                group: "Studio"
            },
            {
                id: "paper-heart",
                label: "Paper heart",
                group: "Studio"
            },
            {
                id: "sand-mobius",
                label: "Sand Möbius",
                group: "Sand"
            },
            {
                id: "sand-donut",
                label: "Sand donut",
                group: "Sand"
            },
            {
                id: "sand-galaxy",
                label: "Sand galaxy",
                group: "Sand"
            },
            {
                id: "sand-bloom",
                label: "Sand bloom",
                group: "Sand"
            },
            {
                id: "sand-maelstrom",
                label: "Sand maelstrom",
                group: "Sand"
            },
            {
                id: "sand-murmuration",
                label: "Sand murmuration",
                group: "Sand"
            },
            {
                id: "sand-globe",
                label: "Sand globe",
                group: "Sand"
            },
            {
                id: "sand-helix",
                label: "Sand helix",
                group: "Sand"
            },
            {
                id: "sand-tornado",
                label: "Sand tornado",
                group: "Sand"
            },
            {
                id: "ink-splash",
                label: "Ink splash",
                group: "Shader"
            },
            {
                id: "voronoi-shatter",
                label: "Voronoi shatter",
                group: "Shader"
            },
            {
                id: "plasma-flow",
                label: "Plasma flow",
                group: "Shader"
            },
            {
                id: "chromatic-bloom",
                label: "Chromatic bloom",
                group: "Shader"
            },
            {
                id: "smoke",
                label: "Smoke",
                group: "Shader"
            },
            {
                id: "heat-melt",
                label: "Heat melt",
                group: "Shader"
            },
            {
                id: "inkwell-drop",
                label: "Inkwell drop",
                group: "Shader"
            },
            {
                id: "zoom-blur-pull",
                label: "Zoom blur pull",
                group: "Shader"
            },
            {
                id: "soft-warp-fade",
                label: "Soft warp fade",
                group: "Shader"
            },
            {
                id: "mosaic-tumble",
                label: "Mosaic tumble",
                group: "Shader"
            },
            {
                id: "pixelfade-wave",
                label: "Pixelfade wave",
                group: "Shader"
            },
            {
                id: "glitch",
                label: "Glitch",
                group: "Shader"
            },
            {
                id: "pixelate",
                label: "Pixelate",
                group: "Shader"
            },
            {
                id: "iris",
                label: "Iris",
                group: "Shader"
            },
            {
                id: "morph",
                label: "Morph",
                group: "Shader"
            },
            {
                id: "crosswarp",
                label: "Crosswarp",
                group: "Shader"
            },
            {
                id: "perlin",
                label: "Perlin",
                group: "Shader"
            },
            {
                id: "directional-wipe",
                label: "Directional wipe",
                group: "Shader"
            },
            {
                id: "fade",
                label: "Fade",
                group: "Shader"
            }
        ]);
    }

    readonly property var filteredTransitionOptions: {
        const q = transitionQuery.trim().toLowerCase();
        if (q.length === 0)
            return transitionOptions;
        return transitionOptions.filter(opt => opt.label.toLowerCase().indexOf(q) >= 0 || opt.id.toLowerCase().indexOf(q) >= 0 || opt.group.toLowerCase().indexOf(q) >= 0);
    }

    readonly property string currentTransitionLabel: {
        const id = Config.wallpaperTransition || "random";
        for (let i = 0; i < transitionOptions.length; i++) {
            if (transitionOptions[i].id === id)
                return transitionOptions[i].label;
        }
        return id;
    }

    // Delayed 350ms hover tooltip for full filename & relative folder (Penpot 30 Contract)
    property bool hoverTipVisible: false
    property string hoverTipName: ""
    property string hoverTipFolder: ""

    readonly property bool isCompact: width < 1100 || height < 800
    readonly property int visibleRadius: isCompact ? 2 : 3

    readonly property var filteredItems: {
        const q = query.trim().toLowerCase();
        if (q.length === 0)
            return WallpaperService.items;
        const tokens = q.split(/\s+/);
        return WallpaperService.items.filter(it => {
            for (let i = 0; i < tokens.length; i++) {
                if (it.searchKey.indexOf(tokens[i]) < 0)
                    return false;
            }
            return true;
        });
    }

    readonly property int itemCount: filteredItems.length
    readonly property int selectedIndex: itemCount > 0 ? ((virtualIndex % itemCount) + itemCount) % itemCount : 0

    readonly property var currentItem: (selectedIndex >= 0 && selectedIndex < itemCount) ? filteredItems[selectedIndex] : null

    readonly property bool isCurrentApplied: WallpaperService.isItemApplied(currentItem)
    readonly property bool isCurrentApplying: !!(currentItem && WallpaperService.applying && WallpaperService.applyingId === currentItem.id)
    readonly property bool isCurrentApplyError: !!(currentItem && WallpaperService.applyError && WallpaperService.applyErrorId === currentItem.id)
    readonly property bool isCurrentUpdatingWorkshop: !!(currentItem && currentItem.isWorkshop && WallpaperService.importing && WallpaperService.updatingWorkshopId === currentItem.id)
    readonly property bool isCurrentRemovingWorkshop: !!(currentItem && currentItem.isWorkshop && WallpaperService.importing && WallpaperService.removingWorkshopId === currentItem.id)
    readonly property bool isConfirmingRemoveCurrent: !!(currentItem && currentItem.isWorkshop && _confirmRemoveId.length > 0 && _confirmRemoveId === currentItem.id)

    // Resolved stage state (Penpot 30 States 04..09)
    readonly property string stageState: {
        if (!WallpaperService.wallpaperDir || WallpaperService.wallpaperDir.length === 0)
            return "unset";
        if (WallpaperService.loading && !WallpaperService.hasLoadedOnce)
            return "loading";
        if (WallpaperService.folderError)
            return "folder_error";
        if (WallpaperService.hasLoadedOnce && WallpaperService.items.length === 0)
            return "empty";
        if (WallpaperService.items.length > 0 && filteredItems.length === 0)
            return "no_results";
        return "ready";
    }

    Behavior on flowPos {
        enabled: win.animateFlow
        NumberAnimation {
            duration: 320
            easing.type: Easing.OutCubic
        }
    }

    NumberAnimation {
        id: entranceAnim
        target: win
        property: "entranceProgress"
        from: 0.0
        to: 1.0
        duration: 420
        easing.type: Easing.OutCubic
    }

    function _interp(dist, stops) {
        const clamped = Math.max(0, Math.min(dist, stops.length - 1));
        const lo = Math.floor(clamped);
        const hi = Math.min(stops.length - 1, lo + 1);
        return stops[lo] + (stops[hi] - stops[lo]) * (clamped - lo);
    }

    function _syncSelectedId() {
        const list = filteredItems;
        const count = list.length;
        const idx = count > 0 ? ((virtualIndex % count) + count) % count : 0;
        const cur = list[idx];
        _selectedId = (cur && cur.id) ? cur.id : "";
        if (_confirmRemoveId.length > 0 && _confirmRemoveId !== _selectedId)
            _confirmRemoveId = "";
    }

    function snapToIndex(idx) {
        const count = filteredItems.length;
        const clamped = count > 0 ? Math.max(0, Math.min(count - 1, idx)) : 0;
        animateFlow = false;
        virtualIndex = clamped;
        flowPos = clamped;
        animateFlow = true;
        _syncSelectedId();
        scheduleVisibleThumbnails();
    }

    function _findAppliedIndex() {
        const list = filteredItems;
        if (list.length === 0)
            return -1;
        if (!WallpaperService.mixedMonitors) {
            if (WallpaperService.currentWallpaperId.length > 0) {
                const byId = list.findIndex(it => it.id === WallpaperService.currentWallpaperId);
                if (byId >= 0)
                    return byId;
            }
            if (WallpaperService.currentWallpaperSource.length > 0) {
                const bySrc = list.findIndex(it => it.source === WallpaperService.currentWallpaperSource);
                if (bySrc >= 0)
                    return bySrc;
            }
            return -1;
        }
        if (screen && screen.name) {
            const monitors = WallpaperService.monitorWallpapers || [];
            for (let i = 0; i < monitors.length; i++) {
                if (monitors[i].monitor === screen.name) {
                    const targetId = monitors[i].id || "";
                    const targetPath = monitors[i].path || "";
                    const idx = list.findIndex(it => (targetId.length > 0 && it.id === targetId) || (targetPath.length > 0 && it.source === targetPath));
                    if (idx >= 0)
                        return idx;
                }
            }
        }
        return -1;
    }

    function _snapToAppliedWallpaper() {
        const appliedIdx = _findAppliedIndex();
        if (appliedIdx < 0)
            return false;
        _syncedToApplied = true;
        snapToIndex(appliedIdx);
        return true;
    }

    function _applyPendingHighlight() {
        const pendingId = WallpaperService.pendingHighlightId;
        if (!pendingId || pendingId.length === 0)
            return false;
        const existsInAll = WallpaperService.items.some(it => it.id === pendingId);
        if (!existsInAll)
            return false;
        WallpaperService.consumePendingHighlight();
        if (query.trim().length > 0 && !filteredItems.some(it => it.id === pendingId)) {
            searchInput.clear();
            query = "";
        }
        const idx = filteredItems.findIndex(it => it.id === pendingId);
        if (idx >= 0) {
            _userNavigated = true;
            _selectedId = pendingId;
            snapToIndex(idx);
            return true;
        }
        return false;
    }

    function selectInitial() {
        if (_applyPendingHighlight())
            return;
        if (filteredItems.length === 0) {
            snapToIndex(0);
            return;
        }
        if (!_userNavigated && !_syncedToApplied && query.trim().length === 0) {
            if (_snapToAppliedWallpaper())
                return;
        }
        if (_selectedId.length > 0) {
            const keepIdx = filteredItems.findIndex(it => it.id === _selectedId);
            if (keepIdx >= 0) {
                snapToIndex(keepIdx);
                return;
            }
        }
        if (!_snapToAppliedWallpaper())
            snapToIndex(0);
    }

    function step(delta) {
        if (filteredItems.length <= 1 || delta === 0)
            return;
        _userNavigated = true;
        animateFlow = true;
        virtualIndex += delta;
        flowPos = virtualIndex;
        _syncSelectedId();
        hideHoverTip();
        scheduleVisibleThumbnails();
    }

    function stepWheel(delta) {
        const now = Date.now();
        if (now - _lastWheelMs < 70)
            return;
        _lastWheelMs = now;
        step(delta);
    }

    function jumpToIndex(targetIdx) {
        const count = filteredItems.length;
        if (count === 0)
            return;
        _userNavigated = true;
        const clamped = Math.max(0, Math.min(count - 1, targetIdx));
        let delta = clamped - selectedIndex;
        // Take shortest modular direction if circular
        if (delta > count / 2)
            delta -= count;
        else if (delta < -count / 2)
            delta += count;

        if (Math.abs(delta) <= visibleRadius + 2) {
            step(delta);
        } else {
            snapToIndex(clamped);
            hideHoverTip();
        }
    }

    function applyAndClose(id) {
        if (!id)
            return;
        _confirmRemoveId = "";
        WallpaperService.applyWallpaper(id);
        ShellState.closePanels();
    }

    function requestVisibleThumbnails() {
        if (!WallpaperService.wallpaperCliSupported || stageState !== "ready" || itemCount === 0)
            return;
        const n = itemCount;
        const center = selectedIndex;
        const radius = Math.min(visibleRadius + 1, Math.floor(n / 2));
        const ordered = [];
        const seen = {};
        const addIdx = idx => {
            const wrapped = ((idx % n) + n) % n;
            const entry = filteredItems[wrapped];
            if (!entry || !entry.id || seen[entry.id])
                return;
            seen[entry.id] = true;
            ordered.push(entry.id);
        };
        addIdx(center);
        for (let d = 1; d <= radius; d++) {
            addIdx(center + d);
            addIdx(center - d);
        }
        WallpaperService.requestThumbnails(ordered);
    }

    function scheduleVisibleThumbnails() {
        if (!WallpaperService.wallpaperCliSupported)
            return;
        thumbRequestTimer.restart();
    }

    function kindIconName(kind) {
        if (kind === "video")
            return "video";
        if (kind === "we")
            return "layers";
        return "image";
    }

    function clearSearch() {
        searchInput.clear();
        panelRoot.forceActiveFocus();
    }

    function requestHoverTip(name, folder) {
        if (!name && !folder)
            return;
        hoverTipName = name || "";
        hoverTipFolder = folder || "";
        hoverTipTimer.restart();
    }

    function hideHoverTip() {
        hoverTipTimer.stop();
        hoverTipVisible = false;
    }

    Timer {
        id: hoverTipTimer
        interval: Config.tooltipDelayMs
        repeat: false
        onTriggered: win.hoverTipVisible = true
    }

    Timer {
        id: previewReloadTimer
        interval: 40
        repeat: false
        onTriggered: win._reloadingPreview = false
    }

    Timer {
        id: thumbRequestTimer
        interval: 80
        repeat: false
        onTriggered: win.requestVisibleThumbnails()
    }

    function updateSearch(text) {
        _userNavigated = true;
        _confirmRemoveId = "";
        const wasSearching = query.trim().length > 0;
        const searching = text.trim().length > 0;
        // Changing query immediately rebinds the filtered list and its current item.
        if (searching && !wasSearching) {
            _preSearchId = currentItem ? currentItem.id : "";
            _preSearchIndex = selectedIndex;
        }
        hideHoverTip();
        query = text;
        if (wasSearching && !searching) {
            const idx = filteredItems.findIndex(it => it.id === _preSearchId);
            snapToIndex(idx >= 0 ? idx : _preSearchIndex);
        } else {
            snapToIndex(0);
        }
    }

    onVisibleRadiusChanged: scheduleVisibleThumbnails()

    Connections {
        target: WallpaperService
        function onWallpaperDirChanged() {
            WallpaperService.hasLoadedOnce = false;
            WallpaperService.refresh();
        }
        function onCurrentWallpaperChanged() {
            if (!win._userNavigated && !win._syncedToApplied && win.query.trim().length === 0 && win.itemCount > 0)
                win._snapToAppliedWallpaper();
        }
        function onMonitorWallpapersChanged() {
            if (!win._userNavigated && !win._syncedToApplied && win.query.trim().length === 0 && win.itemCount > 0)
                win._snapToAppliedWallpaper();
        }
        function onCliModeChanged() {
            if (WallpaperService.wallpaperCliSupported)
                win.scheduleVisibleThumbnails();
        }
    }

    onFilteredItemsChanged: {
        if (_applyPendingHighlight())
            return;
        if (filteredItems.length === 0) {
            snapToIndex(0);
            return;
        }
        if (!_userNavigated && !_syncedToApplied && query.trim().length === 0) {
            if (_snapToAppliedWallpaper())
                return;
        }
        // Preserve viewed wallpaper smoothly by ID across incremental thumbnail updates
        if (_selectedId.length > 0) {
            const idx = filteredItems.findIndex(it => it.id === _selectedId);
            if (idx >= 0) {
                if (idx !== selectedIndex)
                    snapToIndex(idx);
                else
                    scheduleVisibleThumbnails();
                return;
            }
        }
        selectInitial();
    }

    Component.onCompleted: {
        if (!WallpaperService.importing && !WallpaperService.hasPendingPickImport)
            WallpaperService.refresh();
        selectInitial();
        entranceAnim.restart();
        panelRoot.forceActiveFocus();
    }

    WlrLayershell.namespace: "kamimusubi-wallpaper"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WallpaperService.pickingAny ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive

    HyprlandFocusGrab {
        active: !WallpaperService.pickingAny
        windows: ShellState.focusGrabWindows([win])
        onCleared: {
            if (!WallpaperService.pickingAny)
                ShellState.closePanels();
        }
    }

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    margins {
        left: 12
        top: 12
        right: 12
        bottom: 12
    }

    exclusiveZone: 0
    color: "transparent"

    Rectangle {
        id: panelRoot
        anchors.fill: parent
        radius: 20
        color: Theme.panelSurface
        border.width: Theme.windowBorderWidth
        border.color: Theme.windowBorder
        focus: true

        Keys.onLeftPressed: win.step(-1)
        Keys.onRightPressed: win.step(1)
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Home) {
                win.jumpToIndex(0);
                event.accepted = true;
            } else if (event.key === Qt.Key_End) {
                win.jumpToIndex(win.itemCount - 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                searchInput.forceActiveFocus();
                event.accepted = true;
            }
        }
        Keys.onReturnPressed: {
            if (!win.addPopupOpen && !win.transitionPopupOpen && win.stageState === "ready" && win.currentItem)
                win.applyAndClose(win.currentItem.id);
        }
        Keys.onEnterPressed: {
            if (!win.addPopupOpen && !win.transitionPopupOpen && win.stageState === "ready" && win.currentItem)
                win.applyAndClose(win.currentItem.id);
        }
        Keys.onEscapePressed: {
            if (win._confirmRemoveId.length > 0)
                win._confirmRemoveId = "";
            else if (win.addPopupOpen)
                win.addPopupOpen = false;
            else if (win.transitionPopupOpen)
                win.transitionPopupOpen = false;
            else
                ShellState.closePanels();
        }

        // ============================================================
        // Header (Penpot 28/29)
        // ============================================================
        Item {
            id: header
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 14
            anchors.leftMargin: 20
            anchors.rightMargin: 16
            height: 70

            Column {
                id: headerTitleCol
                anchors.left: parent.left
                anchors.right: headerRightCol.left
                anchors.rightMargin: 12
                anchors.top: parent.top
                spacing: 2

                Text {
                    width: parent.width
                    text: "Wallpaper"
                    elide: Text.ElideRight
                    font.family: Theme.fontJp
                    font.pixelSize: 22
                    font.weight: Font.Bold
                    color: Theme.fg
                }

                Text {
                    visible: !Config.saveFailed && parent.width >= 120
                    width: parent.width
                    text: Config.wallpaperDirOverride ? (parent.width < 220 ? "Folder override active" : "Folder set by MIKAHAYAHI_WALLPAPER_DIR") : (parent.width < 220 ? "All monitors" : "All monitors · select to apply and close")
                    elide: Text.ElideRight
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }

                ConfigSaveError {}
            }

            Column {
                id: headerRightCol
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: 6
                spacing: 4

                Row {
                    id: headerControls
                    spacing: win.isCompact ? 6 : 8

                    // Skwd-paper GPU transition effect picker (persisted to config.json)
                    Rectangle {
                        id: transitionPill
                        height: 36
                        width: win.isCompact ? Math.min(110, Math.max(92, transPillRow.implicitWidth + 18)) : Math.min(156, Math.max(102, transPillRow.implicitWidth + 22))
                        radius: 10
                        color: (win.transitionPopupOpen || transPillMa.containsMouse) ? Theme.hoverSurface : Theme.cardSurface
                        border.width: 1
                        border.color: win.transitionPopupOpen ? Theme.focusRing : Theme.cardBorder

                        Behavior on color {
                            ColorAnimation {
                                duration: 120
                            }
                        }

                        Row {
                            id: transPillRow
                            anchors.centerIn: parent
                            spacing: 6

                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "sparkles"
                                size: 14
                                color: Config.wallpaperTransition !== "none" ? Theme.accentSubtle : Theme.fgMuted
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(win.isCompact ? 76 : 108, implicitWidth)
                                elide: Text.ElideRight
                                text: win.currentTransitionLabel
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: Theme.fg
                            }

                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "chevron-down"
                                size: 13
                                color: Theme.fgMuted
                                rotation: win.transitionPopupOpen ? 180 : 0
                                Behavior on rotation {
                                    NumberAnimation {
                                        duration: 160
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: transPillMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!win.transitionPopupOpen)
                                    transitionCard.syncPosition();
                                win.transitionPopupOpen = !win.transitionPopupOpen;
                            }
                        }
                    }

                    // Auto-random rotation toggle + interval selector (persisted to config.json)
                    Rectangle {
                        id: autoRotatePill
                        readonly property var intervalPresets: [15, 30, 60, 120, 360]
                        readonly property string intervalText: {
                            const m = Config.wallpaperIntervalMinutes;
                            if (m >= 60 && m % 60 === 0)
                                return (m / 60) + "h";
                            return m + "m";
                        }

                        function cycleInterval(step) {
                            const cur = Config.wallpaperIntervalMinutes;
                            let idx = intervalPresets.indexOf(cur);
                            if (idx < 0) {
                                idx = 0;
                                for (let i = 0; i < intervalPresets.length; i++) {
                                    if (intervalPresets[i] >= cur) {
                                        idx = i;
                                        break;
                                    }
                                }
                            } else {
                                idx = (idx + step + intervalPresets.length) % intervalPresets.length;
                            }
                            Config.saveWallpaperSettings({
                                intervalMinutes: intervalPresets[idx]
                            });
                        }

                        height: 36
                        width: autoToggleArea.width + 1 + autoIntervalArea.width
                        radius: 10
                        color: Config.wallpaperAutoRandom ? Theme.activeSurface : Theme.cardSurface
                        border.width: 1
                        border.color: Config.wallpaperAutoRandom ? Theme.focusRing : Theme.cardBorder

                        Behavior on color {
                            ColorAnimation {
                                duration: 120
                            }
                        }

                        Row {
                            anchors.fill: parent

                            // Left: Auto-random ON/OFF toggle
                            Item {
                                id: autoToggleArea
                                width: win.isCompact ? 62 : 76
                                height: parent.height

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 6

                                    LucideIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: "shuffle"
                                        size: 15
                                        color: Config.wallpaperAutoRandom ? Theme.accentSubtle : Theme.fgMuted
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Auto"
                                        font.family: Theme.fontUi
                                        font.pixelSize: 12
                                        font.weight: Config.wallpaperAutoRandom ? Font.DemiBold : Font.Normal
                                        color: Config.wallpaperAutoRandom ? Theme.accentSubtle : Theme.fgMuted
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Config.saveWallpaperSettings({
                                        autoRandom: !Config.wallpaperAutoRandom
                                    })
                                }
                            }

                            Rectangle {
                                width: 1
                                height: 18
                                anchors.verticalCenter: parent.verticalCenter
                                color: Theme.border
                            }

                            // Right: Interval cycler (15m / 30m / 1h / 2h / 6h)
                            Item {
                                id: autoIntervalArea
                                width: win.isCompact ? 40 : 46
                                height: parent.height

                                Text {
                                    anchors.centerIn: parent
                                    text: autoRotatePill.intervalText
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: Config.wallpaperAutoRandom ? Theme.fg : Theme.fgMuted
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mouse => autoRotatePill.cycleInterval(mouse.button === Qt.RightButton ? -1 : 1)
                                    onWheel: wheel => autoRotatePill.cycleInterval(wheel.angleDelta.y > 0 ? 1 : -1)
                                }
                            }
                        }
                    }

                    // Folder / Change source
                    Rectangle {
                        id: folderBtn
                        width: win.isCompact ? 108 : 156
                        height: 36
                        radius: 10
                        color: folderMa.pressed ? Theme.pressedSurface : (folderMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface)
                        border.width: 1
                        border.color: Theme.border

                        Behavior on color {
                            ColorAnimation {
                                duration: 120
                            }
                        }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 8

                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "folder"
                                size: 18
                                color: Theme.fgMuted
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 26
                                text: WallpaperService.folderLabel
                                elide: Text.ElideRight
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                color: Theme.fg
                            }
                        }

                        MouseArea {
                            id: folderMa
                            enabled: !Config.wallpaperDirOverride
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                win.transitionPopupOpen = false;
                                win.addPopupOpen = false;
                                WallpaperService.chooseFolder();
                            }
                        }
                    }

                    // Add local media / link project / fetch Steam Workshop
                    Rectangle {
                        id: addBtn
                        visible: WallpaperService.wallpaperCliSupported
                        width: win.isCompact ? 36 : Math.max(76, addBtnRow.implicitWidth + 20)
                        height: 36
                        radius: 10
                        color: (win.addPopupOpen || WallpaperService.importing) ? Theme.activeSurface : (addBtnMa.pressed ? Theme.pressedSurface : (addBtnMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface))
                        border.width: 1
                        border.color: (win.addPopupOpen || WallpaperService.importing) ? Theme.focusRing : Theme.border

                        Behavior on color {
                            ColorAnimation {
                                duration: 120
                            }
                        }

                        Row {
                            id: addBtnRow
                            anchors.centerIn: parent
                            spacing: 6

                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: WallpaperService.importing ? "loader" : "plus"
                                size: 16
                                color: (win.addPopupOpen || WallpaperService.importing) ? Theme.accentSubtle : Theme.fgMuted

                                RotationAnimator on rotation {
                                    from: 0
                                    to: 360
                                    duration: 900
                                    loops: Animation.Infinite
                                    running: WallpaperService.importing
                                }
                            }

                            Text {
                                visible: !win.isCompact
                                anchors.verticalCenter: parent.verticalCenter
                                text: WallpaperService.importing ? "Adding" : "Add"
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: (win.addPopupOpen || WallpaperService.importing) ? Theme.accentSubtle : Theme.fg
                            }
                        }

                        MouseArea {
                            id: addBtnMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                addPopup.anchorTarget = addBtn;
                                win.addPopupOpen = !win.addPopupOpen;
                            }
                        }
                    }

                    // Folder / Reload
                    Rectangle {
                        id: reloadBtn
                        width: 36
                        height: 36
                        radius: 10
                        color: reloadMa.pressed ? Theme.pressedSurface : (reloadMa.containsMouse ? Theme.hoverSurface : Theme.pillSurface)
                        border.width: 1
                        border.color: Theme.border

                        Behavior on color {
                            ColorAnimation {
                                duration: 120
                            }
                        }

                        LucideIcon {
                            anchors.centerIn: parent
                            name: "refresh-cw"
                            size: 18
                            color: Theme.fgMuted

                            RotationAnimator on rotation {
                                from: 0
                                to: 360
                                duration: 900
                                loops: Animation.Infinite
                                running: WallpaperService.loading
                            }
                        }

                        MouseArea {
                            id: reloadMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: WallpaperService.refresh()
                        }
                    }

                    // Search / Filename, folder, type, Workshop ID
                    Rectangle {
                        id: searchBox
                        width: win.isCompact ? 190 : 296
                        height: 36
                        radius: 10
                        color: Theme.cardSurface
                        border.width: searchInput.activeFocus ? 1.5 : 1
                        border.color: searchInput.activeFocus ? Theme.focusRing : Theme.cardBorder

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.IBeamCursor
                            onPressed: mouse => {
                                searchInput.forceActiveFocus();
                                mouse.accepted = false;
                            }
                        }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 6
                            spacing: 8

                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "search"
                                size: 16
                                color: Theme.fgMuted
                            }

                            TextInput {
                                id: searchInput
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 24 - (win.query.length > 0 ? 34 : 6)
                                onTextChanged: win.updateSearch(text)
                                font.family: Theme.fontJp
                                font.pixelSize: 12
                                color: Theme.fg
                                selectionColor: Theme.accent
                                selectedTextColor: Theme.fgOnAccent
                                clip: true

                                Text {
                                    id: searchPlaceholder
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    elide: Text.ElideRight
                                    visible: searchInput.text.length === 0 && !searchInput.inputMethodComposing
                                    text: WallpaperService.wallpaperCliSupported ? (win.isCompact ? "Search name, type, ID" : "Search name, folder, type or ID") : (win.isCompact ? "Search wallpapers" : "Search by filename or folder")
                                    font.family: Theme.fontJp
                                    font.pixelSize: 12
                                    color: Theme.fgMuted
                                }

                                Keys.onLeftPressed: event => {
                                    if (searchInput.text.length === 0) {
                                        win.step(-1);
                                        event.accepted = true;
                                    }
                                }
                                Keys.onRightPressed: event => {
                                    if (searchInput.text.length === 0) {
                                        win.step(1);
                                        event.accepted = true;
                                    }
                                }
                                Keys.onPressed: event => {
                                    if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                                        panelRoot.forceActiveFocus();
                                        event.accepted = true;
                                    }
                                }
                                Keys.onReturnPressed: event => {
                                    if (searchInput.inputMethodComposing) {
                                        event.accepted = false;
                                        return;
                                    }
                                    if (!win.addPopupOpen && !win.transitionPopupOpen && win.stageState === "ready" && win.currentItem)
                                        win.applyAndClose(win.currentItem.id);
                                }
                                Keys.onEnterPressed: event => {
                                    if (searchInput.inputMethodComposing) {
                                        event.accepted = false;
                                        return;
                                    }
                                    if (!win.addPopupOpen && !win.transitionPopupOpen && win.stageState === "ready" && win.currentItem)
                                        win.applyAndClose(win.currentItem.id);
                                }
                                Keys.onEscapePressed: event => {
                                    if (searchInput.inputMethodComposing) {
                                        event.accepted = false;
                                        return;
                                    }
                                    if (win.addPopupOpen)
                                        win.addPopupOpen = false;
                                    else if (win.transitionPopupOpen)
                                        win.transitionPopupOpen = false;
                                    else
                                        ShellState.closePanels();
                                }
                            }

                            Rectangle {
                                visible: win.query.length > 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: 26
                                height: 26
                                radius: 8
                                color: clearSearchMa.containsMouse ? Theme.hoverSurface : Theme.pillSurface
                                border.width: 1
                                border.color: Theme.border

                                LucideIcon {
                                    anchors.centerIn: parent
                                    name: "x"
                                    size: 13
                                    color: Theme.fgMuted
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
                    }

                    // Selector / Close
                    Rectangle {
                        id: closeBtn
                        width: 36
                        height: 36
                        radius: 10
                        color: closeMa.pressed ? Theme.pressedSurface : (closeMa.containsMouse ? Theme.hoverSurface : Theme.pillSurface)
                        border.width: 1
                        border.color: Theme.border

                        Behavior on color {
                            ColorAnimation {
                                duration: 120
                            }
                        }

                        LucideIcon {
                            anchors.centerIn: parent
                            name: "x"
                            size: 18
                            color: Theme.fgMuted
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

                Text {
                    x: searchBox.x
                    width: searchBox.width
                    text: {
                        if (win.stageState === "unset")
                            return "No folder selected";
                        if (win.stageState === "loading")
                            return "Loading…";
                        if (win.stageState === "folder_error")
                            return "Could not load folder";
                        const noun = WallpaperService.wallpaperCliSupported ? (win.itemCount === 1 ? " wallpaper" : " wallpapers") : (win.itemCount === 1 ? " image" : " images");
                        return win.itemCount + noun + " · by name";
                    }
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }
            }
        }

        // ============================================================
        // Large Preview Stage
        // ============================================================
        Rectangle {
            id: previewStage
            anchors.top: header.bottom
            anchors.topMargin: 8
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.bottom: metaBar.top
            anchors.bottomMargin: 8
            radius: 14
            color: "#20252d"
            border.width: 1
            border.color: Theme.border
            clip: true

            readonly property string currentPreviewUrl: (!win._reloadingPreview && win.stageState === "ready" && win.currentItem) ? (win.currentItem.previewUrl || "") : ""
            readonly property bool hasPreviewSource: currentPreviewUrl.length > 0

            Rectangle {
                id: previewMask
                anchors.fill: previewImage
                radius: 13
                visible: false
                layer.enabled: true
                layer.smooth: true
            }

            Image {
                id: previewImage
                visible: win.stageState === "ready" && previewStage.hasPreviewSource && status !== Image.Error
                anchors.fill: parent
                anchors.margins: 1
                clip: true
                source: previewStage.currentPreviewUrl
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(1600, 900)
                cache: false
                asynchronous: true
                smooth: true
                layer.enabled: visible && status === Image.Ready && GraphicsInfo.api !== GraphicsInfo.Software
                layer.smooth: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: previewMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
            }

            // Placeholder for video / WE wallpapers whose preview thumbnail/poster is pending or unavailable
            Column {
                visible: win.stageState === "ready" && !!win.currentItem && !previewStage.hasPreviewSource
                anchors.centerIn: parent
                width: Math.min(440, parent.width - 48)
                spacing: 10

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 64
                    height: 64
                    radius: 16
                    color: Theme.bgHover
                    border.width: 1
                    border.color: Theme.border

                    LucideIcon {
                        anchors.centerIn: parent
                        name: (win.currentItem && win.currentItem.thumbFailed) ? "image-off" : win.kindIconName(win.currentItem ? win.currentItem.kind : "static")
                        size: 28
                        color: (win.currentItem && win.currentItem.thumbFailed) ? Theme.criticalFg : Theme.accentSubtle
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: win.currentItem ? win.currentItem.title : ""
                    font.family: Theme.fontJp
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8

                    LucideIcon {
                        visible: !!(win.currentItem && !win.currentItem.thumbFailed)
                        anchors.verticalCenter: parent.verticalCenter
                        name: "loader"
                        size: 14
                        color: Theme.focusRing

                        RotationAnimator on rotation {
                            from: 0
                            to: 360
                            duration: 900
                            loops: Animation.Infinite
                            running: win.stageState === "ready" && !!win.currentItem && !previewStage.hasPreviewSource && !win.currentItem.thumbFailed
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: {
                            if (!win.currentItem)
                                return "";
                            if (win.currentItem.thumbFailed)
                                return win.currentItem.thumbError || "Preview unavailable";
                            return "Preparing " + win.currentItem.kindLabel + " preview…";
                        }
                        font.family: Theme.fontJp
                        font.pixelSize: 12
                        color: (win.currentItem && win.currentItem.thumbFailed) ? Theme.criticalFg : Theme.fgMuted
                    }
                }

                StageActionButton {
                    visible: !!(win.currentItem && win.currentItem.thumbFailed && WallpaperService.wallpaperCliSupported)
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 164
                    iconName: "refresh-cw"
                    label: "Retry preview"
                    onClicked: {
                        if (win.currentItem)
                            WallpaperService.retryThumbnail(win.currentItem.id);
                    }
                }

                Text {
                    visible: !!(win.currentItem && win.currentItem.thumbFailed)
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "You can still apply this wallpaper or pick another"
                    font.family: Theme.fontJp
                    font.pixelSize: 11
                    color: Theme.fgMuted
                }
            }

            MouseArea {
                visible: win.stageState === "ready" && (!previewStage.hasPreviewSource || previewImage.status !== Image.Error)
                anchors.fill: parent
                z: -1
                onWheel: wheel => {
                    if (wheel.angleDelta.y > 0 || wheel.angleDelta.x > 0)
                        win.stepWheel(-1);
                    else
                        win.stepWheel(1);
                }
                onDoubleClicked: {
                    if (win.currentItem)
                        win.applyAndClose(win.currentItem.id);
                }
                onClicked: panelRoot.forceActiveFocus()
            }

            // Import / Update progress, error or warning toast (top-right of preview stage)
            Rectangle {
                id: importToast
                visible: (WallpaperService.importing || WallpaperService.importError || WallpaperService.importWarning.length > 0) && !win.addPopupOpen
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 10
                z: 40
                width: Math.min(340, parent.width - 20)
                height: importToastCol.implicitHeight + 20
                radius: 12
                color: WallpaperService.importError ? "#442e35" : Theme.standaloneSurface
                border.width: 1
                border.color: WallpaperService.importError ? Theme.criticalFg : (WallpaperService.importing ? Theme.focusRing : Theme.cardBorder)

                Column {
                    id: importToastCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 8

                    Row {
                        width: parent.width
                        spacing: 8

                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: WallpaperService.importing ? "loader" : (WallpaperService.importError ? "alert-circle" : "check")
                            size: 15
                            color: WallpaperService.importing ? Theme.accentSubtle : (WallpaperService.importError ? Theme.criticalFg : Theme.accentSubtle)

                            RotationAnimator on rotation {
                                from: 0
                                to: 360
                                duration: 900
                                loops: Animation.Infinite
                                running: WallpaperService.importing
                            }
                        }

                        Text {
                            width: parent.width - 23 - (WallpaperService.importing ? 0 : 24)
                            wrapMode: Text.WordWrap
                            text: WallpaperService.importing ? (WallpaperService.importStatusText || "Importing wallpaper…") : (WallpaperService.importError ? WallpaperService.importErrorReason : WallpaperService.importWarning)
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            color: WallpaperService.importError ? Theme.criticalFg : Theme.fg
                        }

                        Rectangle {
                            visible: !WallpaperService.importing
                            anchors.top: parent.top
                            width: 22
                            height: 22
                            radius: 6
                            color: dismissToastMa.containsMouse ? Theme.hoverSurface : "transparent"

                            LucideIcon {
                                anchors.centerIn: parent
                                name: "x"
                                size: 12
                                color: Theme.fgMuted
                            }

                            MouseArea {
                                id: dismissToastMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: WallpaperService.clearImportFeedback()
                            }
                        }
                    }

                    Row {
                        visible: WallpaperService.importError && !WallpaperService.importing
                        spacing: 8

                        Rectangle {
                            height: 26
                            width: retryImpRow.implicitWidth + 18
                            radius: 7
                            color: retryImpMa.pressed ? Theme.pressedSurface : (retryImpMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface)
                            border.width: 1
                            border.color: Theme.border
                            opacity: retryImpMa.enabled ? 1.0 : 0.5

                            Row {
                                id: retryImpRow
                                anchors.centerIn: parent
                                spacing: 5

                                LucideIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "refresh-cw"
                                    size: 12
                                    color: Theme.fg
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Retry"
                                    font.family: Theme.fontUi
                                    font.pixelSize: 11
                                    color: Theme.fg
                                }
                            }

                            MouseArea {
                                id: retryImpMa
                                anchors.fill: parent
                                enabled: !WallpaperService.importing && !WallpaperService.pickingAny
                                hoverEnabled: true
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: WallpaperService.retryLastImport()
                            }
                        }

                        Rectangle {
                            visible: WallpaperService.importErrorReason.indexOf("Steam") >= 0 || WallpaperService.importErrorReason.indexOf("--user") >= 0
                            height: 26
                            width: setUserRow.implicitWidth + 18
                            radius: 7
                            color: setUserMa.pressed ? Theme.pressedSurface : (setUserMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface)
                            border.width: 1
                            border.color: Theme.border

                            Row {
                                id: setUserRow
                                anchors.centerIn: parent
                                spacing: 5

                                LucideIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "user"
                                    size: 12
                                    color: Theme.fg
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Set username"
                                    font.family: Theme.fontUi
                                    font.pixelSize: 11
                                    color: Theme.fg
                                }
                            }

                            MouseArea {
                                id: setUserMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    addPopup.anchorTarget = addBtn;
                                    win.addPopupOpen = true;
                                    addPopup.focusUserInput();
                                }
                            }
                        }
                    }
                }
            }

            // State 11: Mixed Monitors Info Card
            Rectangle {
                visible: win.stageState === "ready" && WallpaperService.mixedMonitors
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.margins: 14
                width: Math.min(340, parent.width - 28)
                height: mixedCol.implicitHeight + 24
                radius: 12
                color: Theme.standaloneSurface
                border.width: 1
                border.color: Theme.cardBorder

                Column {
                    id: mixedCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 6

                    Row {
                        spacing: 8
                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "monitor"
                            size: 16
                            color: Theme.fgMuted
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Different per monitor"
                            font.family: Theme.fontJp
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }
                    }

                    Repeater {
                        model: WallpaperService.monitorWallpapers
                        delegate: Text {
                            required property var modelData
                            width: mixedCol.width
                            text: modelData.monitor + "：" + modelData.name
                            elide: Text.ElideRight
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                            color: Theme.fgMuted
                        }
                    }

                    Text {
                        width: mixedCol.width
                        text: "Selecting a wallpaper applies to all monitors"
                        font.family: Theme.fontJp
                        font.pixelSize: 11
                        color: Theme.accentSubtle
                    }
                }
            }

            // State 08: Single Image Load Failure
            Item {
                visible: win.stageState === "ready" && previewStage.hasPreviewSource && previewImage.status === Image.Error
                anchors.centerIn: parent
                width: Math.min(440, parent.width - 40)
                height: imgErrRow.implicitHeight

                Row {
                    id: imgErrRow
                    anchors.centerIn: parent
                    spacing: 20

                    Rectangle {
                        width: 160
                        height: 104
                        radius: 10
                        color: Theme.bgHover
                        border.width: 1
                        border.color: Theme.border

                        Column {
                            anchors.centerIn: parent
                            spacing: 8

                            LucideIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                name: "image-off"
                                size: 28
                                color: Theme.criticalFg
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "Could not load image"
                                font.family: Theme.fontJp
                                font.pixelSize: 12
                                color: Theme.criticalFg
                            }
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        width: 220

                        Text {
                            width: parent.width
                            text: win.currentItem ? win.currentItem.title : ""
                            elide: Text.ElideRight
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }

                        Text {
                            width: parent.width
                            text: "Check the image file"
                            font.family: Theme.fontJp
                            font.pixelSize: 12
                            color: Theme.fgMuted
                        }

                        StageActionButton {
                            width: 160
                            iconName: "refresh-cw"
                            label: "Reload"
                            onClicked: {
                                win._reloadingPreview = true;
                                previewReloadTimer.restart();
                            }
                        }

                        Text {
                            width: parent.width
                            text: "You can still choose another wallpaper"
                            font.family: Theme.fontJp
                            font.pixelSize: 11
                            color: Theme.fgMuted
                        }
                    }
                }
            }

            // State 04: Folder Unset
            Column {
                visible: win.stageState === "unset"
                anchors.centerIn: parent
                spacing: 10

                LucideIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "folder"
                    size: 32
                    color: Theme.fgMuted
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Choose a wallpaper folder"
                    font.family: Theme.fontJp
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Images in subfolders are included automatically"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }

                Item {
                    width: 1
                    height: 6
                }

                StageActionButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 168
                    iconName: "folder"
                    visible: !Config.wallpaperDirOverride
                    label: "Choose folder"
                    onClicked: WallpaperService.chooseFolder()
                }
            }

            // State 05: Initial Loading Skeleton
            Item {
                visible: win.stageState === "loading"
                anchors.fill: parent
                anchors.margins: 16

                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    color: Theme.bgHover
                    opacity: 0.45
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 12

                    LucideIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: "loader"
                        size: 28
                        color: Theme.focusRing

                        RotationAnimator on rotation {
                            from: 0
                            to: 360
                            duration: 1000
                            loops: Animation.Infinite
                            running: win.stageState === "loading"
                        }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Loading wallpapers…"
                        font.family: Theme.fontJp
                        font.pixelSize: 13
                        color: Theme.fg
                    }
                }
            }

            // State 06: Empty Folder
            Column {
                id: emptyStageCol
                visible: win.stageState === "empty"
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: (importToast.visible && previewStage.height < 280) ? Math.min(38, Math.round(importToast.height * 0.48)) : 0
                width: Math.min(540, parent.width - 32)
                spacing: win.isCompact ? 6 : 10

                LucideIcon {
                    visible: !(importToast.visible && previewStage.height < 280)
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "image"
                    size: 28
                    color: Theme.fgMuted
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: WallpaperService.wallpaperCliSupported ? "No wallpapers found" : "No images found"
                    font.family: Theme.fontJp
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: WallpaperService.wallpaperCliSupported ? "Add local images or videos, link a project, or fetch from Steam Workshop" : "Check the folder and its subfolders"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }

                Item {
                    width: 1
                    height: 4
                }

                Row {
                    id: emptyActionRow
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: win.isCompact ? 8 : 12

                    StageActionButton {
                        id: emptyAddBtn
                        visible: WallpaperService.wallpaperCliSupported
                        enabled: !WallpaperService.importing && !WallpaperService.pickingAny
                        width: win.isCompact ? 156 : 176
                        iconName: "plus"
                        label: "Add / Workshop"
                        onClicked: {
                            addPopup.anchorTarget = null;
                            win.addPopupOpen = true;
                        }
                    }

                    StageActionButton {
                        width: win.isCompact ? 120 : 140
                        iconName: "refresh-cw"
                        label: "Reload"
                        onClicked: WallpaperService.refresh()
                    }

                    StageActionButton {
                        width: win.isCompact ? 140 : 156
                        iconName: "folder"
                        visible: !Config.wallpaperDirOverride
                        enabled: !WallpaperService.pickingAny
                        label: "Change folder"
                        onClicked: WallpaperService.chooseFolder()
                    }
                }
            }

            // State 07: No Search Results
            Column {
                visible: win.stageState === "no_results"
                anchors.centerIn: parent
                spacing: 10

                LucideIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "search"
                    size: 28
                    color: Theme.fgMuted
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No matching wallpapers"
                    font.family: Theme.fontJp
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No results for \"" + win.query.trim() + "\""
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }

                Item {
                    width: 1
                    height: 6
                }

                StageActionButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 160
                    iconName: "x"
                    label: "Clear search"
                    onClicked: win.clearSearch()
                }
            }

            // State 09: Folder Load Failure
            Column {
                id: folderErrorCol
                visible: win.stageState === "folder_error"
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: (importToast.visible && previewStage.height < 280) ? Math.min(38, Math.round(importToast.height * 0.48)) : 0
                width: Math.min(500, parent.width - 32)
                spacing: win.isCompact ? 6 : 10

                LucideIcon {
                    visible: !(importToast.visible && previewStage.height < 280)
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "alert-circle"
                    size: 28
                    color: Theme.criticalFg
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: "Could not read folder"
                    font.family: Theme.fontJp
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Theme.criticalFg
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: WallpaperService.folderErrorReason || "Check folder permissions"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }

                Item {
                    width: 1
                    height: 4
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: win.isCompact ? 8 : 12

                    StageActionButton {
                        width: win.isCompact ? 132 : 156
                        iconName: "refresh-cw"
                        label: "Retry"
                        onClicked: WallpaperService.refresh()
                    }

                    StageActionButton {
                        width: win.isCompact ? 144 : 156
                        iconName: "folder"
                        visible: !Config.wallpaperDirOverride
                        enabled: !WallpaperService.pickingAny
                        label: "Change folder"
                        onClicked: WallpaperService.chooseFolder()
                    }
                }
            }
        }

        // ============================================================
        // Candidate Metadata & Apply Status Bar
        // ============================================================
        Item {
            id: metaBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.bottom: coverflowStrip.top
            anchors.bottomMargin: 4
            height: 46

            Item {
                anchors.left: parent.left
                anchors.right: statusArea.left
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                height: 44

                Column {
                    anchors.fill: parent
                    spacing: 2

                    MarqueeText {
                        width: parent.width
                        text: (win.stageState === "ready" && win.currentItem) ? win.currentItem.title : ""
                        font.family: Theme.fontJp
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    MarqueeText {
                        width: parent.width
                        text: (win.stageState === "ready" && win.currentItem) ? win.currentItem.folder : ""
                        font.family: Theme.fontJp
                        font.pixelSize: 12
                        color: Theme.fgMuted
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                    onEntered: {
                        if (win.stageState === "ready" && win.currentItem)
                            win.requestHoverTip(win.currentItem.title, win.currentItem.folder);
                    }
                    onExited: win.hideHoverTip()
                }
            }

            Row {
                id: statusArea
                visible: win.stageState === "ready" && !!win.currentItem
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                // Media kind badge (Image / Video / WE Scene / WE Video) matched in height with action buttons
                Rectangle {
                    id: metaKindPill
                    objectName: "metaKindBadge"
                    visible: win.stageState === "ready" && !!win.currentItem && (WallpaperService.wallpaperCliSupported || win.currentItem.kind !== "static")
                    anchors.verticalCenter: parent.verticalCenter
                    height: 28
                    width: metaKindRow.implicitWidth + 20
                    radius: 8
                    color: (win.currentItem && win.currentItem.kind !== "static") ? Theme.withAlpha(Theme.activeSurface, 0.60) : Theme.withAlpha(Theme.bgCard, 0.50)
                    border.width: 1
                    border.color: (win.currentItem && win.currentItem.kind !== "static") ? Theme.focusRing : Theme.cardBorder

                    Row {
                        id: metaKindRow
                        anchors.centerIn: parent
                        spacing: 6

                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: win.kindIconName(win.currentItem ? win.currentItem.kind : "static")
                            size: 13
                            color: (win.currentItem && win.currentItem.kind !== "static") ? Theme.accentSubtle : Theme.fgMuted
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.currentItem ? win.currentItem.kindLabel : ""
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: (win.currentItem && win.currentItem.kind !== "static") ? Theme.accentSubtle : Theme.fgMuted
                        }
                    }
                }

                Rectangle {
                    id: metaKindDivider
                    objectName: "metaKindDivider"
                    visible: metaKindPill.visible
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: 16
                    color: Theme.withAlpha(Theme.border, 0.75)
                }

                // Update selected Steam Workshop item
                Rectangle {
                    id: updateWorkshopBtn
                    visible: !!(win.currentItem && win.currentItem.isWorkshop && WallpaperService.wallpaperCliSupported)
                    anchors.verticalCenter: parent.verticalCenter
                    height: 28
                    width: updWsRow.implicitWidth + 20
                    radius: 8
                    color: win.isCurrentUpdatingWorkshop ? Theme.activeSurface : (updWsMa.pressed ? Theme.pressedSurface : (updWsMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface))
                    border.width: 1
                    border.color: win.isCurrentUpdatingWorkshop ? Theme.focusRing : Theme.border
                    opacity: ((WallpaperService.importing || WallpaperService.pickingAny) && !win.isCurrentUpdatingWorkshop) ? 0.5 : 1.0

                    Row {
                        id: updWsRow
                        anchors.centerIn: parent
                        spacing: 6

                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: win.isCurrentUpdatingWorkshop ? "loader" : "download"
                            size: 13
                            color: win.isCurrentUpdatingWorkshop ? Theme.accentSubtle : Theme.fgMuted

                            RotationAnimator on rotation {
                                from: 0
                                to: 360
                                duration: 900
                                loops: Animation.Infinite
                                running: win.isCurrentUpdatingWorkshop
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.isCurrentUpdatingWorkshop ? "Updating…" : "Update"
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: win.isCurrentUpdatingWorkshop ? Theme.accentSubtle : Theme.fg
                        }
                    }

                    MouseArea {
                        id: updWsMa
                        anchors.fill: parent
                        enabled: !WallpaperService.importing && !WallpaperService.pickingAny
                        hoverEnabled: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            win._confirmRemoveId = "";
                            if (win.currentItem && !WallpaperService.importing && !WallpaperService.pickingAny)
                                WallpaperService.updateWorkshopItem(win.currentItem.workshopId || win.currentItem.id);
                        }
                    }
                }

                // Remove selected Steam Workshop item (two-click inline confirm)
                Rectangle {
                    id: removeWorkshopBtn
                    objectName: "removeWorkshopButton"
                    visible: !!(win.currentItem && win.currentItem.isWorkshop && WallpaperService.wallpaperCliSupported)
                    anchors.verticalCenter: parent.verticalCenter
                    height: 28
                    width: remWsRow.implicitWidth + 20
                    radius: 8
                    color: win.isCurrentRemovingWorkshop ? Theme.activeSurface : (win.isConfirmingRemoveCurrent ? "#442e35" : (remWsMa.pressed ? Theme.pressedSurface : (remWsMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface)))
                    border.width: 1
                    border.color: win.isCurrentRemovingWorkshop ? Theme.focusRing : (win.isConfirmingRemoveCurrent ? Theme.criticalFg : Theme.border)
                    opacity: ((WallpaperService.importing || WallpaperService.pickingAny) && !win.isCurrentRemovingWorkshop) ? 0.5 : (win.isCurrentApplied && !win.isConfirmingRemoveCurrent ? 0.65 : 1.0)

                    Behavior on color {
                        ColorAnimation {
                            duration: 120
                        }
                    }

                    Row {
                        id: remWsRow
                        anchors.centerIn: parent
                        spacing: 6

                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: win.isCurrentRemovingWorkshop ? "loader" : "trash-2"
                            size: 13
                            color: win.isCurrentRemovingWorkshop ? Theme.accentSubtle : (win.isConfirmingRemoveCurrent ? Theme.criticalFg : Theme.fgMuted)

                            RotationAnimator on rotation {
                                from: 0
                                to: 360
                                duration: 900
                                loops: Animation.Infinite
                                running: win.isCurrentRemovingWorkshop
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.isCurrentRemovingWorkshop ? "Removing…" : (win.isConfirmingRemoveCurrent ? "Confirm?" : "Remove")
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            font.weight: win.isConfirmingRemoveCurrent ? Font.DemiBold : Font.Medium
                            color: win.isCurrentRemovingWorkshop ? Theme.accentSubtle : (win.isConfirmingRemoveCurrent ? Theme.criticalFg : Theme.fg)
                        }
                    }

                    MouseArea {
                        id: remWsMa
                        anchors.fill: parent
                        enabled: !WallpaperService.importing && !WallpaperService.pickingAny
                        hoverEnabled: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (!win.currentItem || WallpaperService.importing || WallpaperService.pickingAny)
                                return;
                            if (win.isCurrentApplied) {
                                win._confirmRemoveId = "";
                                WallpaperService.removeWorkshopItem(win.currentItem.workshopId || win.currentItem.id);
                                return;
                            }
                            if (!win.isConfirmingRemoveCurrent) {
                                win._confirmRemoveId = win.currentItem.id;
                                return;
                            }
                            win._confirmRemoveId = "";
                            WallpaperService.removeWorkshopItem(win.currentItem.workshopId || win.currentItem.id);
                        }
                    }
                }

                Text {
                    id: applyErrorText
                    visible: win.isCurrentApplyError
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, Math.max(120, Math.round(metaBar.width * 0.34)))
                    elide: Text.ElideRight
                    text: WallpaperService.applyErrorReason || "Check the wallpaper service"
                    font.family: Theme.fontJp
                    font.pixelSize: 11
                    color: Theme.fgMuted
                }

                Rectangle {
                    id: statusPill
                    objectName: "applyStatusButton"
                    anchors.verticalCenter: parent.verticalCenter
                    height: 28
                    width: statusRow.implicitWidth + 24
                    radius: 8
                    color: {
                        if (win.isCurrentApplyError)
                            return "#442e35";
                        if (win.isCurrentApplying || win.isCurrentApplied)
                            return Theme.activeSurface;
                        if (applyPillMa.pressed)
                            return Theme.pressedSurface;
                        if (applyPillMa.containsMouse)
                            return Theme.hoverSurface;
                        return Theme.cardSurface;
                    }
                    border.width: (win.isCurrentApplied || win.isCurrentApplying || win.isCurrentApplyError) ? 0 : 1
                    border.color: Theme.border

                    Behavior on color {
                        ColorAnimation {
                            duration: 120
                        }
                    }

                    Row {
                        id: statusRow
                        anchors.centerIn: parent
                        spacing: 6

                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: {
                                if (win.isCurrentApplyError)
                                    return "alert-circle";
                                if (win.isCurrentApplying)
                                    return "loader";
                                if (win.isCurrentApplied)
                                    return "check";
                                return "eye";
                            }
                            size: 16
                            color: {
                                if (win.isCurrentApplyError)
                                    return Theme.criticalFg;
                                if (win.isCurrentApplying || win.isCurrentApplied)
                                    return Theme.accentSubtle;
                                return applyPillMa.containsMouse ? Theme.fg : Theme.fgMuted;
                            }

                            RotationAnimator on rotation {
                                from: 0
                                to: 360
                                duration: 900
                                loops: Animation.Infinite
                                running: win.isCurrentApplying
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: {
                                if (win.isCurrentApplyError)
                                    return "Failed to apply";
                                if (win.isCurrentApplying)
                                    return "Applying…";
                                if (win.isCurrentApplied)
                                    return WallpaperService.posterFallback ? "Applied · Poster fallback" : "Applied · All monitors";
                                return applyPillMa.containsMouse ? "Click to apply" : "Previewing";
                            }
                            font.family: Theme.fontJp
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: {
                                if (win.isCurrentApplyError)
                                    return Theme.criticalFg;
                                if (win.isCurrentApplying || win.isCurrentApplied)
                                    return Theme.accentSubtle;
                                return applyPillMa.containsMouse ? Theme.fg : Theme.fgMuted;
                            }
                        }
                    }

                    MouseArea {
                        id: applyPillMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: (!win.isCurrentApplied && !win.isCurrentApplying) ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (win.currentItem && !win.isCurrentApplied)
                                win.applyAndClose(win.currentItem.id);
                        }
                    }
                }

                Rectangle {
                    visible: win.isCurrentApplyError
                    anchors.verticalCenter: parent.verticalCenter
                    height: 28
                    width: retryRow.implicitWidth + 20
                    radius: 8
                    color: retryApplyMa.pressed ? Theme.pressedSurface : (retryApplyMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface)
                    border.width: 1
                    border.color: Theme.border

                    Row {
                        id: retryRow
                        anchors.centerIn: parent
                        spacing: 6

                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "refresh-cw"
                            size: 14
                            color: Theme.fg
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Retry"
                            font.family: Theme.fontJp
                            font.pixelSize: 12
                            color: Theme.fg
                        }
                    }

                    MouseArea {
                        id: retryApplyMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (win.currentItem)
                                win.applyAndClose(win.currentItem.id);
                        }
                    }
                }
            }
        }

        // ============================================================
        // Bottom Revolver Coverflow Strip (Rystal-shell inspired curved wheel)
        // ============================================================
        Item {
            id: coverflowStrip
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.bottom: footerBar.top
            anchors.bottomMargin: 8
            height: win.isCompact ? Math.min(230, Math.max(185, Math.round(win.height * 0.31))) : Math.min(350, Math.max(265, Math.round(win.height * 0.34)))
            clip: true

            // Responsive card dimensions matching Rystal-shell revolver scale
            readonly property real cardBaseH: Math.round(height * 0.72)
            readonly property real cardBaseW: Math.round(cardBaseH * 1.62)
            readonly property real step1X: Math.min(cardBaseW * 0.78, width * 0.21)
            readonly property real stepOuterX: Math.min(cardBaseW * 0.50, width * 0.135)
            // Keep a spare card on each side of the visible arc as it moves.
            readonly property int poolRadius: win.visibleRadius + 1
            readonly property int poolSize: 2 * poolRadius + 1
            readonly property int firstPosition: Math.round(win.flowPos) - poolRadius

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: wheel => {
                    if (wheel.angleDelta.y > 0 || wheel.angleDelta.x > 0)
                        win.stepWheel(-1);
                    else
                        win.stepWheel(1);
                }
            }

            // State 05: Loading Skeleton Thumbnails
            Row {
                visible: win.stageState === "loading"
                anchors.centerIn: parent
                spacing: 16

                Repeater {
                    model: win.isCompact ? 3 : 5
                    delegate: Rectangle {
                        required property int index
                        readonly property bool isMid: index === (win.isCompact ? 1 : 2)
                        width: isMid ? coverflowStrip.cardBaseW : Math.round(coverflowStrip.cardBaseW * 0.76)
                        height: isMid ? coverflowStrip.cardBaseH : Math.round(coverflowStrip.cardBaseH * 0.76)
                        anchors.verticalCenter: parent.verticalCenter
                        radius: 14
                        color: Theme.bgHover
                        opacity: isMid ? 0.55 : 0.32
                    }
                }
            }

            // Shared rounded mask texture (always layered so newly-revealed cards always bind a valid texture provider)
            Rectangle {
                id: sharedCardMask
                width: Math.max(1, coverflowStrip.cardBaseW - 8)
                height: Math.max(1, coverflowStrip.cardBaseH - 8)
                // Let the sampler blend tilted edges into transparent pixels outside the mask.
                readonly property int padding: 2
                radius: 16
                visible: false
                layer.enabled: true
                layer.sourceRect: Qt.rect(-padding, -padding, width + 2 * padding, height + 2 * padding)
                layer.smooth: true
                layer.mipmap: true
            }

            Repeater {
                model: win.stageState === "ready" ? Math.min(win.itemCount, coverflowStrip.poolSize) : 0

                delegate: Item {
                    id: cfCard
                    required property int index

                    readonly property int n: win.itemCount
                    readonly property int itemIndex: {
                        const size = coverflowStrip.poolSize;
                        if (n <= size)
                            return index;
                        // A slot keeps its position until it leaves the arc, then wraps
                        // to the far side. Use the unbounded position across N-1 <-> 0.
                        const first = coverflowStrip.firstPosition;
                        const position = first + (((index - first) % size) + size) % size;
                        return ((position % n) + n) % n;
                    }
                    readonly property var entry: win.filteredItems[itemIndex]
                    // Shortest signed modular distance from animated win.flowPos
                    readonly property real offset: {
                        if (n <= 1)
                            return 0.0;
                        const raw = itemIndex - win.flowPos;
                        return (((raw % n) + n + n * 0.5) % n) - n * 0.5;
                    }
                    readonly property real dist: Math.abs(offset)
                    readonly property real dir: offset === 0 ? 0 : (offset > 0 ? 1 : -1)
                    readonly property bool inWindow: dist <= (win.visibleRadius + 1.05)

                    readonly property bool isCenter: dist < 0.45
                    readonly property bool isApplied: WallpaperService.isItemApplied(entry)
                    readonly property bool isApplying: !!entry && WallpaperService.applying && WallpaperService.applyingId === entry.id
                    readonly property string cardImageSource: (inWindow && entry && entry.thumbUrl) ? entry.thumbUrl : ""

                    // Rystal-shell revolver math: scale, horizontal spread, downward circular arc, 3D tilt
                    readonly property real cardScale: win._interp(dist, [1.06, 0.88, 0.75, 0.63, 0.52])
                    readonly property real horiz: dist <= 1.0 ? dist * coverflowStrip.step1X : coverflowStrip.step1X + (dist - 1.0) * coverflowStrip.stepOuterX
                    readonly property real arcDrop: win._interp(dist, [0.0, coverflowStrip.height * 0.11, coverflowStrip.height * 0.24, coverflowStrip.height * 0.39, coverflowStrip.height * 0.54])
                    readonly property real wheelTiltZ: dir * win._interp(dist, [0, 6.5, 12.5, 18.0, 23.0])
                    readonly property real wheelYawY: -dir * win._interp(dist, [0, 20.0, 32.0, 42.0, 50.0])
                    readonly property real cardOpacity: win._interp(dist, [1.0, 0.96, 0.86, 0.70, 0.0]) * win.entranceProgress

                    visible: !!entry && inWindow && cardOpacity > 0.01
                    width: coverflowStrip.cardBaseW
                    height: coverflowStrip.cardBaseH
                    x: (coverflowStrip.width - width) * 0.5 + dir * horiz
                    y: Math.round(coverflowStrip.height * 0.07) + arcDrop + (1.0 - win.entranceProgress) * 64
                    z: 100 - Math.round(dist * 16)
                    opacity: cardOpacity

                    transform: [
                        Scale {
                            origin.x: cfCard.width * 0.5
                            origin.y: cfCard.height * 0.5
                            xScale: cfCard.cardScale
                            yScale: cfCard.cardScale
                        },
                        Rotation {
                            origin.x: cfCard.width * 0.5
                            origin.y: cfCard.height * 0.5
                            axis {
                                x: 0
                                y: 1
                                z: 0
                            }
                            angle: cfCard.wheelYawY
                        },
                        Rotation {
                            origin.x: cfCard.width * 0.5
                            origin.y: cfCard.height * 0.5
                            axis {
                                x: 0
                                y: 0
                                z: 1
                            }
                            angle: cfCard.wheelTiltZ
                        }
                    ]

                    // Subtle accent back-glow on center card (Rystal-shell inspired)
                    Rectangle {
                        visible: cfCard.isCenter
                        anchors.fill: parent
                        anchors.margins: -4
                        radius: 22
                        color: "transparent"
                        border.width: 4
                        border.color: Theme.withAlpha(Theme.accent, 0.28)
                    }

                    Rectangle {
                        id: cardFrame
                        anchors.fill: parent
                        radius: 18
                        color: Theme.cardSurface
                        border.width: (cfCard.isCenter || cfCard.isApplied) ? 2 : 1
                        border.color: (cfCard.isCenter || cfCard.isApplied) ? Theme.focusRing : (cardMa.containsMouse ? Theme.withAlpha(Theme.accent, 0.65) : Theme.cardBorder)

                        Rectangle {
                            id: thumbContainer
                            anchors.fill: parent
                            anchors.margins: 4
                            radius: 16
                            color: thumbImg.status === Image.Error ? Theme.bgHover : "#20252d"

                            // Wrap Image in a clipped Item so layer.effect masks in exact card UV space (not pre-crop image UVs)
                            Item {
                                id: thumbClip
                                anchors.fill: parent
                                clip: true
                                layer.enabled: cfCard.inWindow && thumbImg.status === Image.Ready && GraphicsInfo.api !== GraphicsInfo.Software
                                layer.smooth: true
                                layer.effect: MultiEffect {
                                    // Match the mask padding without shrinking the thumbnail.
                                    paddingRect: Qt.rect(sharedCardMask.padding, sharedCardMask.padding, sharedCardMask.padding, sharedCardMask.padding)
                                    maskEnabled: true
                                    maskSource: sharedCardMask
                                    maskThresholdMin: 0.5
                                    maskSpreadAtMin: 1.0
                                }

                                Image {
                                    id: thumbImg
                                    anchors.fill: parent
                                    visible: cfCard.cardImageSource.length > 0 && status !== Image.Error
                                    source: cfCard.cardImageSource
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize: Qt.size(520, 320)
                                    cache: true
                                    asynchronous: true
                                    smooth: true
                                }
                            }

                            // Placeholder when a video/WE card thumbnail has not been generated yet or failed
                            Column {
                                visible: !!cfCard.entry && cfCard.cardImageSource.length === 0
                                anchors.centerIn: parent
                                spacing: 6

                                LucideIcon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    name: (cfCard.entry && cfCard.entry.thumbFailed) ? "image-off" : win.kindIconName(cfCard.entry ? cfCard.entry.kind : "static")
                                    size: cfCard.isCenter ? 28 : 22
                                    color: (cfCard.entry && cfCard.entry.thumbFailed) ? Theme.criticalFg : Theme.fgMuted
                                }

                                LucideIcon {
                                    visible: !!(cfCard.entry && !cfCard.entry.thumbFailed && WallpaperService.isThumbLoading(cfCard.entry.id))
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    name: "loader"
                                    size: 14
                                    color: Theme.focusRing

                                    RotationAnimator on rotation {
                                        from: 0
                                        to: 360
                                        duration: 900
                                        loops: Animation.Infinite
                                        running: visible
                                    }
                                }
                            }

                            // Subtle non-selected dim overlay matching inner image radius
                            Rectangle {
                                anchors.fill: parent
                                radius: 16
                                color: cfCard.isCenter ? "transparent" : Qt.rgba(0, 0, 0, cardMa.containsMouse ? 0.06 : 0.16)
                                Behavior on color {
                                    ColorAnimation {
                                        duration: 160
                                    }
                                }
                            }

                            LucideIcon {
                                visible: cfCard.cardImageSource.length > 0 && thumbImg.status === Image.Error
                                anchors.centerIn: parent
                                name: "image-off"
                                size: cfCard.isCenter ? 28 : 20
                                color: Theme.criticalFg
                            }
                        }

                        // Readable kind pill for video & Wallpaper Engine cards
                        Rectangle {
                            visible: !!cfCard.entry && cfCard.entry.kind !== "static"
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.margins: 10
                            height: 22
                            width: cardKindRow.implicitWidth + 12
                            radius: 7
                            color: Theme.withAlpha(Theme.bgCard, 0.86)
                            border.width: 1
                            border.color: Theme.cardBorder

                            Row {
                                id: cardKindRow
                                anchors.centerIn: parent
                                spacing: 4

                                LucideIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: win.kindIconName(cfCard.entry ? cfCard.entry.kind : "static")
                                    size: 11
                                    color: Theme.accentSubtle
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: cfCard.entry ? cfCard.entry.kindLabel : ""
                                    font.family: Theme.fontUi
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    color: Theme.fg
                                }
                            }
                        }

                        // Persistent Applied Check Badge (Penpot 28/29/30)
                        Rectangle {
                            visible: cfCard.isApplied
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 10
                            width: 26
                            height: 26
                            radius: 8
                            color: Theme.accent

                            LucideIcon {
                                anchors.centerIn: parent
                                name: "check"
                                size: 15
                                color: Theme.fgOnAccent
                            }
                        }

                        // Applying Pending Badge
                        Rectangle {
                            visible: cfCard.isApplying && !cfCard.isApplied
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 10
                            width: 26
                            height: 26
                            radius: 8
                            color: Theme.pillSurface
                            border.width: 1
                            border.color: Theme.border

                            LucideIcon {
                                anchors.centerIn: parent
                                name: "loader"
                                size: 14
                                color: Theme.accentSubtle

                                RotationAnimator on rotation {
                                    from: 0
                                    to: 360
                                    duration: 900
                                    loops: Animation.Infinite
                                    running: cfCard.isApplying
                                }
                            }
                        }

                        MouseArea {
                            id: cardMa
                            anchors.fill: parent
                            enabled: cfCard.dist <= (win.visibleRadius + 0.35)
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: {
                                if (cfCard.entry)
                                    win.requestHoverTip(cfCard.entry.title, cfCard.entry.folder);
                            }
                            onExited: win.hideHoverTip()
                            onClicked: {
                                panelRoot.forceActiveFocus();
                                if (cfCard.isCenter) {
                                    win.applyAndClose(cfCard.entry.id);
                                } else {
                                    win.step(Math.round(cfCard.offset));
                                }
                            }
                        }
                    }
                }
            }

            // Browse / Previous Button
            BrowseNavButton {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                z: 200
                iconName: "chevron-left"
                enabled: win.stageState === "ready" && win.itemCount > 1
                onClicked: {
                    panelRoot.forceActiveFocus();
                    win.step(-1);
                }
            }

            // Browse / Next Button
            BrowseNavButton {
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                z: 200
                iconName: "chevron-right"
                enabled: win.stageState === "ready" && win.itemCount > 1
                onClicked: {
                    panelRoot.forceActiveFocus();
                    win.step(1);
                }
            }
        }

        // ============================================================
        // Footer Bar
        // ============================================================
        Item {
            id: footerBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 12
            height: 28

            Rectangle {
                anchors.centerIn: parent
                width: Math.max(76, posText.implicitWidth + 24)
                height: 28
                radius: 9
                color: Theme.pillSurface
                border.width: 1
                border.color: Theme.border

                Text {
                    id: posText
                    anchors.centerIn: parent
                    text: win.stageState === "ready" && win.itemCount > 0 ? ((win.selectedIndex + 1) + " / " + win.itemCount) : "0 / 0"
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    color: (win.stageState === "ready" && win.itemCount > 1) ? Theme.fg : Theme.fgMuted
                }
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "← → / Scroll to browse   Enter / Click to apply & close"
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fgMuted
            }
        }

        // ============================================================
        // 350ms Hover Tooltip for Full Filename & Relative Folder
        // ============================================================
        Rectangle {
            visible: win.hoverTipVisible && (win.hoverTipName.length > 0 || win.hoverTipFolder.length > 0)
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: coverflowStrip.top
            anchors.bottomMargin: 56
            z: 250
            width: Math.min(parent.width - 64, Math.max(tipName.implicitWidth, tipFolder.implicitWidth) + 28)
            height: tipCol.implicitHeight + 16
            radius: 10
            color: Theme.standaloneSurface
            border.width: 1
            border.color: Theme.cardBorder

            Column {
                id: tipCol
                anchors.fill: parent
                anchors.margins: 10
                spacing: 2

                Text {
                    id: tipName
                    width: parent.width
                    text: win.hoverTipName
                    elide: Text.ElideMiddle
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }

                Text {
                    id: tipFolder
                    width: parent.width
                    text: win.hoverTipFolder
                    elide: Text.ElideMiddle
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                    color: Theme.fgMuted
                }
            }
        }

        // ============================================================
        // Skwd-paper Transition Selector Popup
        // ============================================================
        Rectangle {
            id: transitionScrim
            visible: win.transitionPopupOpen || transitionCard.opacity > 0.01
            anchors.fill: parent
            radius: 20
            color: Qt.rgba(0, 0, 0, win.transitionPopupOpen ? 0.30 : 0.0)
            z: 300

            Behavior on color {
                ColorAnimation {
                    duration: 170
                    easing.type: Easing.OutCubic
                }
            }

            MouseArea {
                anchors.fill: parent
                enabled: win.transitionPopupOpen
                onClicked: win.transitionPopupOpen = false
            }

            Rectangle {
                id: transitionCard
                property real anchorX: 16
                property real anchorY: 64

                function syncPosition() {
                    const pt = transitionPill.mapToItem(panelRoot, 0, transitionPill.height + 6);
                    if (pt) {
                        anchorX = Math.max(16, Math.min(panelRoot.width - width - 16, Math.round(pt.x)));
                        anchorY = Math.max(16, Math.round(pt.y));
                    }
                }

                visible: opacity > 0.01
                enabled: win.transitionPopupOpen
                width: 264
                height: Math.min(panelRoot.height - anchorY - 16, 420)
                x: anchorX
                y: anchorY
                radius: 14
                color: Theme.bgCard
                border.width: 1
                border.color: Theme.cardBorder
                clip: true

                opacity: win.transitionPopupOpen ? 1.0 : 0.0
                scale: win.transitionPopupOpen ? 1.0 : 0.94
                transformOrigin: Item.TopLeft

                transform: Translate {
                    y: win.transitionPopupOpen ? 0 : -10
                    Behavior on y {
                        NumberAnimation {
                            duration: 190
                            easing.type: Easing.OutCubic
                        }
                    }
                }
                Behavior on opacity {
                    NumberAnimation {
                        duration: 160
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: 190
                        easing.type: Easing.OutCubic
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    z: -1
                }

                Item {
                    id: transPopHeader
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 40

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 7

                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "sparkles"
                            size: 14
                            color: Theme.accent
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Transition Effect"
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 1
                        color: Theme.cardBorder
                    }
                }

                // Speed / Duration presets (Auto = 1.4s shader / 1.8s sand / 3-4s studio; persisted until reboot)
                Item {
                    id: transDurBar
                    anchors.top: transPopHeader.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 38

                    Row {
                        anchors.centerIn: parent
                        spacing: 4

                        Repeater {
                            model: [
                                {
                                    ms: 0,
                                    label: "Auto"
                                },
                                {
                                    ms: 1200,
                                    label: "1.2s"
                                },
                                {
                                    ms: 1800,
                                    label: "1.8s"
                                },
                                {
                                    ms: 2500,
                                    label: "2.5s"
                                },
                                {
                                    ms: 3500,
                                    label: "3.5s"
                                }
                            ]

                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool sel: Config.wallpaperTransitionDurationMs === modelData.ms
                                width: 46
                                height: 24
                                radius: 7
                                color: sel ? Theme.activeSurface : (durMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface)
                                border.width: 1
                                border.color: sel ? Theme.focusRing : Theme.cardBorder

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    font.family: Theme.fontUi
                                    font.pixelSize: 11
                                    font.weight: sel ? Font.DemiBold : Font.Normal
                                    color: sel ? Theme.accentSubtle : Theme.fgMuted
                                }

                                MouseArea {
                                    id: durMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Config.saveSessionWallpaperTransition({
                                        transitionDurationMs: modelData.ms
                                    })
                                }
                            }
                        }
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 1
                        color: Theme.cardBorder
                    }
                }

                // Inline search input for transitions
                Item {
                    id: transSearchWrap
                    anchors.top: transDurBar.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 44

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        anchors.topMargin: 7
                        anchors.bottomMargin: 5
                        radius: 8
                        color: Theme.cardSurface
                        border.width: transSearchInput.activeFocus ? 1.5 : 1
                        border.color: transSearchInput.activeFocus ? Theme.focusRing : Theme.cardBorder

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 7
                            spacing: 6

                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "search"
                                size: 13
                                color: Theme.fgMuted
                            }

                            Item {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 13 - 6 - (transClearBtn.visible ? 22 : 0)
                                height: 22

                                Text {
                                    visible: transSearchInput.text.length === 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Search transitions…"
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    color: Theme.fgMuted
                                }

                                TextInput {
                                    id: transSearchInput
                                    anchors.fill: parent
                                    verticalAlignment: TextInput.AlignVCenter
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    color: Theme.fg
                                    clip: true
                                    selectByMouse: true
                                    onTextChanged: {
                                        win.transitionQuery = text;
                                        transOptFlick.contentY = 0;
                                    }
                                    Keys.onTabPressed: event => {
                                        event.accepted = true;
                                    }
                                    Keys.onBacktabPressed: event => {
                                        event.accepted = true;
                                    }
                                    Keys.onEscapePressed: {
                                        if (text.length > 0)
                                            clear();
                                        else
                                            win.transitionPopupOpen = false;
                                    }
                                    Keys.onReturnPressed: {
                                        if (win.filteredTransitionOptions.length > 0) {
                                            Config.saveSessionWallpaperTransition({
                                                transition: win.filteredTransitionOptions[0].id
                                            });
                                            win.transitionPopupOpen = false;
                                        }
                                    }
                                    Keys.onEnterPressed: {
                                        if (win.filteredTransitionOptions.length > 0) {
                                            Config.saveSessionWallpaperTransition({
                                                transition: win.filteredTransitionOptions[0].id
                                            });
                                            win.transitionPopupOpen = false;
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                id: transClearBtn
                                visible: transSearchInput.text.length > 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: 18
                                height: 18
                                radius: 9
                                color: transClearMa.containsMouse ? Theme.hoverSurface : "transparent"

                                LucideIcon {
                                    anchors.centerIn: parent
                                    name: "x"
                                    size: 11
                                    color: Theme.fgMuted
                                }

                                MouseArea {
                                    id: transClearMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: transSearchInput.clear()
                                }
                            }
                        }
                    }
                }

                Flickable {
                    id: transOptFlick
                    anchors.top: transSearchWrap.bottom
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 8
                    anchors.topMargin: 2
                    contentWidth: width
                    contentHeight: transOptCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: transOptCol
                        width: parent.width
                        spacing: 2

                        Text {
                            visible: win.filteredTransitionOptions.length === 0
                            width: parent.width
                            topPadding: 18
                            bottomPadding: 18
                            horizontalAlignment: Text.AlignHCenter
                            text: "No matching transitions"
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            color: Theme.fgMuted
                        }

                        Repeater {
                            model: win.filteredTransitionOptions

                            delegate: Column {
                                required property var modelData
                                required property int index
                                readonly property bool showGroup: index === 0 || win.filteredTransitionOptions[index - 1].group !== modelData.group
                                readonly property bool selected: (Config.wallpaperTransition || "random") === modelData.id

                                width: transOptCol.width
                                spacing: 2

                                Text {
                                    visible: parent.showGroup
                                    topPadding: index === 0 ? 2 : 8
                                    bottomPadding: 2
                                    leftPadding: 10
                                    text: modelData.group
                                    font.family: Theme.fontUi
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    color: Theme.fgMuted
                                }

                                Rectangle {
                                    width: parent.width
                                    height: 32
                                    radius: 8
                                    color: parent.selected ? Theme.activeSurface : (optMa.containsMouse ? Theme.hoverSurface : "transparent")

                                    Row {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 8

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width - 24
                                            elide: Text.ElideRight
                                            text: modelData.label
                                            font.family: Theme.fontUi
                                            font.pixelSize: 12
                                            font.weight: selected ? Font.DemiBold : Font.Normal
                                            color: selected ? Theme.accentSubtle : Theme.fg
                                        }

                                        LucideIcon {
                                            visible: selected
                                            anchors.verticalCenter: parent.verticalCenter
                                            name: "check"
                                            size: 14
                                            color: Theme.accent
                                        }
                                    }

                                    MouseArea {
                                        id: optMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Config.saveSessionWallpaperTransition({
                                                transition: modelData.id
                                            });
                                            win.transitionPopupOpen = false;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ============================================================
        // Add Local Media / Link / Steam Workshop Fetch Popup
        // ============================================================
        WallpaperAddPopup {
            id: addPopup
            open: win.addPopupOpen
            hostContainer: panelRoot
            anchorTarget: addBtn
            onCloseRequested: win.addPopupOpen = false
        }
    }

    component BrowseNavButton: Rectangle {
        id: navBtn
        property string iconName: "chevron-left"
        signal clicked

        width: 36
        height: 36
        radius: 10
        color: !enabled ? Theme.pillSurface : (navMa.pressed ? Theme.pressedSurface : (navMa.containsMouse ? Theme.hoverSurface : Theme.pillSurface))
        border.width: 1
        border.color: Theme.border
        opacity: enabled ? 1.0 : 0.42

        Behavior on color {
            ColorAnimation {
                duration: 120
            }
        }

        LucideIcon {
            anchors.centerIn: parent
            name: navBtn.iconName
            size: 18
            color: Theme.fgMuted
        }

        MouseArea {
            id: navMa
            anchors.fill: parent
            enabled: navBtn.enabled
            hoverEnabled: true
            cursorShape: navBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: navBtn.clicked()
        }
    }

    component StageActionButton: Rectangle {
        id: actBtn
        property string iconName: "folder"
        property string label: ""
        signal clicked

        height: 36
        radius: 10
        color: !enabled ? Theme.cardSurface : (actMa.pressed ? Theme.pressedSurface : (actMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface))
        border.width: 1
        border.color: Theme.border
        opacity: enabled ? 1.0 : 0.5

        Behavior on color {
            ColorAnimation {
                duration: 120
            }
        }

        Row {
            anchors.centerIn: parent
            spacing: 8

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: actBtn.iconName
                size: 18
                color: Theme.fg
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: actBtn.label
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fg
            }
        }

        MouseArea {
            id: actMa
            anchors.fill: parent
            enabled: actBtn.enabled
            hoverEnabled: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: actBtn.clicked()
        }
    }
}
