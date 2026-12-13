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

    property string _selectedPath: ""
    property string _preSearchPath: ""
    property int _preSearchIndex: 0
    property bool _reloadingPreview: false
    property bool _userNavigated: false
    property bool _syncedToApplied: false
    property bool transitionPopupOpen: false
    property string transitionQuery: ""

    onTransitionPopupOpenChanged: {
        if (transitionPopupOpen) {
            transitionQuery = "";
            transSearchInput.text = "";
            transOptFlick.contentY = 0;
            Qt.callLater(() => { transSearchInput.forceActiveFocus(); });
        } else {
            transitionQuery = "";
            transSearchInput.text = "";
            panelRoot.forceActiveFocus();
        }
    }

    readonly property var transitionOptions: {
        const list = [
            { id: "random", label: "Random", group: "Auto" },
            { id: "none", label: "Instant (Off)", group: "Auto" }
        ];
        if (WallpaperService.drawingAvailable) {
            list.push({ id: "drawing", label: "Drawing", group: "Studio" });
            list.push({ id: "drawing-rainbow", label: "Drawing (Rainbow)", group: "Studio" });
        }
        return list.concat([
            { id: "photo-cutout", label: "Photo cutout", group: "Studio" },
            { id: "slat-turn", label: "Slat turn", group: "Studio" },
            { id: "crop-relay", label: "Crop relay", group: "Studio" },
            { id: "sunlit-arcade", label: "Sunlit arcade", group: "Studio" },
            { id: "paper-heart", label: "Paper heart", group: "Studio" },
            { id: "sand-mobius", label: "Sand Möbius", group: "Sand" },
            { id: "sand-donut", label: "Sand donut", group: "Sand" },
            { id: "sand-galaxy", label: "Sand galaxy", group: "Sand" },
            { id: "sand-bloom", label: "Sand bloom", group: "Sand" },
            { id: "sand-maelstrom", label: "Sand maelstrom", group: "Sand" },
            { id: "sand-murmuration", label: "Sand murmuration", group: "Sand" },
            { id: "sand-globe", label: "Sand globe", group: "Sand" },
            { id: "sand-helix", label: "Sand helix", group: "Sand" },
            { id: "sand-tornado", label: "Sand tornado", group: "Sand" },
            { id: "ink-splash", label: "Ink splash", group: "Shader" },
            { id: "voronoi-shatter", label: "Voronoi shatter", group: "Shader" },
            { id: "plasma-flow", label: "Plasma flow", group: "Shader" },
            { id: "chromatic-bloom", label: "Chromatic bloom", group: "Shader" },
            { id: "smoke", label: "Smoke", group: "Shader" },
            { id: "heat-melt", label: "Heat melt", group: "Shader" },
            { id: "inkwell-drop", label: "Inkwell drop", group: "Shader" },
            { id: "zoom-blur-pull", label: "Zoom blur pull", group: "Shader" },
            { id: "soft-warp-fade", label: "Soft warp fade", group: "Shader" },
            { id: "mosaic-tumble", label: "Mosaic tumble", group: "Shader" },
            { id: "pixelfade-wave", label: "Pixelfade wave", group: "Shader" },
            { id: "glitch", label: "Glitch", group: "Shader" },
            { id: "pixelate", label: "Pixelate", group: "Shader" },
            { id: "iris", label: "Iris", group: "Shader" },
            { id: "morph", label: "Morph", group: "Shader" },
            { id: "crosswarp", label: "Crosswarp", group: "Shader" },
            { id: "perlin", label: "Perlin", group: "Shader" },
            { id: "directional-wipe", label: "Directional wipe", group: "Shader" },
            { id: "fade", label: "Fade", group: "Shader" }
        ]);
    }

    readonly property var filteredTransitionOptions: {
        const q = transitionQuery.trim().toLowerCase();
        if (q.length === 0)
            return transitionOptions;
        return transitionOptions.filter(opt =>
            opt.label.toLowerCase().indexOf(q) >= 0 ||
            opt.id.toLowerCase().indexOf(q) >= 0 ||
            opt.group.toLowerCase().indexOf(q) >= 0
        );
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
        return WallpaperService.items.filter(it => it.searchKey.indexOf(q) >= 0);
    }

    readonly property int itemCount: filteredItems.length
    readonly property int selectedIndex: itemCount > 0
        ? ((virtualIndex % itemCount) + itemCount) % itemCount
        : 0

    readonly property var currentItem: (selectedIndex >= 0 && selectedIndex < itemCount)
        ? filteredItems[selectedIndex]
        : null

    readonly property bool isCurrentApplied: !!(currentItem && !WallpaperService.mixedMonitors && WallpaperService.currentWallpaper === currentItem.path)
    readonly property bool isCurrentApplying: !!(currentItem && WallpaperService.applying && WallpaperService.applyingPath === currentItem.path)
    readonly property bool isCurrentApplyError: !!(currentItem && WallpaperService.applyError && WallpaperService.applyErrorPath === currentItem.path)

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

    function _syncSelectedPath() {
        _selectedPath = filteredItems[selectedIndex]?.path ?? "";
    }

    function snapToIndex(idx) {
        const clamped = itemCount > 0 ? Math.max(0, Math.min(itemCount - 1, idx)) : 0;
        animateFlow = false;
        virtualIndex = clamped;
        flowPos = clamped;
        animateFlow = true;
        _syncSelectedPath();
    }

    function _appliedWallpaperPath() {
        if (WallpaperService.currentWallpaper.length > 0)
            return WallpaperService.currentWallpaper;
        if (WallpaperService.mixedMonitors && screen && screen.name) {
            const list = WallpaperService.monitorWallpapers || [];
            for (let i = 0; i < list.length; i++) {
                if (list[i].monitor === screen.name && list[i].path)
                    return list[i].path;
            }
        }
        return "";
    }

    function _snapToAppliedWallpaper() {
        if (itemCount === 0)
            return false;
        const target = _appliedWallpaperPath();
        if (!target)
            return false;
        const appliedIdx = filteredItems.findIndex(it => it.path === target);
        if (appliedIdx < 0)
            return false;
        _syncedToApplied = true;
        snapToIndex(appliedIdx);
        return true;
    }

    function selectInitial() {
        if (itemCount === 0) {
            snapToIndex(0);
            return;
        }
        if (!_userNavigated && !_syncedToApplied && query.trim().length === 0) {
            if (_snapToAppliedWallpaper())
                return;
        }
        if (_selectedPath.length > 0) {
            const keepIdx = filteredItems.findIndex(it => it.path === _selectedPath);
            if (keepIdx >= 0) {
                snapToIndex(keepIdx);
                return;
            }
        }
        if (!_snapToAppliedWallpaper())
            snapToIndex(0);
    }

    function step(delta) {
        if (itemCount <= 1 || delta === 0)
            return;
        _userNavigated = true;
        animateFlow = true;
        virtualIndex += delta;
        flowPos = virtualIndex;
        _syncSelectedPath();
        hideHoverTip();
    }

    function stepWheel(delta) {
        const now = Date.now();
        if (now - _lastWheelMs < 70)
            return;
        _lastWheelMs = now;
        step(delta);
    }

    function jumpToIndex(targetIdx) {
        if (itemCount === 0)
            return;
        _userNavigated = true;
        const clamped = Math.max(0, Math.min(itemCount - 1, targetIdx));
        let delta = clamped - selectedIndex;
        // Take shortest modular direction if circular
        if (delta > itemCount / 2)
            delta -= itemCount;
        else if (delta < -itemCount / 2)
            delta += itemCount;

        if (Math.abs(delta) <= visibleRadius + 2) {
            step(delta);
        } else {
            snapToIndex(clamped);
            hideHoverTip();
        }
    }

    function applyAndClose(path) {
        if (!path)
            return;
        WallpaperService.applyWallpaper(path);
        ShellState.closePanels();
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

    function updateSearch(text) {
        _userNavigated = true;
        const wasSearching = query.trim().length > 0;
        const searching = text.trim().length > 0;
        // Changing query immediately rebinds the filtered list and its current item.
        if (searching && !wasSearching) {
            _preSearchPath = currentItem ? currentItem.path : "";
            _preSearchIndex = selectedIndex;
        }
        hideHoverTip();
        query = text;
        if (wasSearching && !searching) {
            const idx = filteredItems.findIndex(it => it.path === _preSearchPath);
            snapToIndex(idx >= 0 ? idx : _preSearchIndex);
        } else {
            snapToIndex(0);
        }
    }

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
    }

    onFilteredItemsChanged: {
        if (itemCount === 0) {
            snapToIndex(0);
            return;
        }
        if (!_userNavigated && !_syncedToApplied && query.trim().length === 0) {
            if (_snapToAppliedWallpaper())
                return;
        }
        // Preserve viewed wallpaper smoothly across background thumbnail refreshes
        if (_selectedPath.length > 0) {
            const idx = filteredItems.findIndex(it => it.path === _selectedPath);
            if (idx >= 0) {
                if (idx !== selectedIndex)
                    snapToIndex(idx);
                return;
            }
        }
        selectInitial();
    }

    Component.onCompleted: {
        WallpaperService.refresh();
        selectInitial();
        entranceAnim.restart();
        panelRoot.forceActiveFocus();
    }

    WlrLayershell.namespace: "kamimusubi-wallpaper"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WallpaperService.pickingFolder ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive

    HyprlandFocusGrab {
        active: !WallpaperService.pickingFolder
        windows: ShellState.focusGrabWindows([win])
        onCleared: {
            if (!WallpaperService.pickingFolder)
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
            if (win.stageState === "ready" && win.currentItem)
                win.applyAndClose(win.currentItem.path);
        }
        Keys.onEnterPressed: {
            if (win.stageState === "ready" && win.currentItem)
                win.applyAndClose(win.currentItem.path);
        }
        Keys.onEscapePressed: {
            if (win.transitionPopupOpen)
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
                anchors.left: parent.left
                anchors.top: parent.top
                spacing: 2

                Text {
                    text: "Wallpaper"
                    font.family: Theme.fontJp
                    font.pixelSize: 22
                    font.weight: Font.Bold
                    color: Theme.fg
                }

                Text {
                    visible: !Config.saveFailed
                    text: Config.wallpaperDirOverride ? "Folder set by MIKAHAYAHI_WALLPAPER_DIR"
                                                      : "All monitors · select to apply and close"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }

                ConfigSaveError {}
            }

            Column {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: 6
                spacing: 4

                Row {
                    id: headerControls
                    spacing: 10

                    // Skwd-paper GPU transition effect picker (persisted to config.json)
                    Rectangle {
                        id: transitionPill
                        height: 36
                        width: Math.min(win.isCompact ? 132 : 164, Math.max(106, transPillRow.implicitWidth + 22))
                        radius: 10
                        color: (win.transitionPopupOpen || transPillMa.containsMouse) ? Theme.hoverSurface : Theme.cardSurface
                        border.width: 1
                        border.color: win.transitionPopupOpen ? Theme.focusRing : Theme.cardBorder

                        Behavior on color { ColorAnimation { duration: 120 } }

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
                                Behavior on rotation { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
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
                            Config.saveWallpaperSettings({ intervalMinutes: intervalPresets[idx] });
                        }

                        height: 36
                        width: autoToggleArea.width + 1 + autoIntervalArea.width
                        radius: 10
                        color: Config.wallpaperAutoRandom ? Theme.activeSurface : Theme.cardSurface
                        border.width: 1
                        border.color: Config.wallpaperAutoRandom ? Theme.focusRing : Theme.cardBorder

                        Behavior on color { ColorAnimation { duration: 120 } }

                        Row {
                            anchors.fill: parent

                            // Left: Auto-random ON/OFF toggle
                            Item {
                                id: autoToggleArea
                                width: win.isCompact ? 68 : 76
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
                                    onClicked: Config.saveWallpaperSettings({ autoRandom: !Config.wallpaperAutoRandom })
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
                                width: 46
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
                        width: win.isCompact ? 128 : 168
                        height: 36
                        radius: 10
                        color: folderMa.pressed
                            ? Theme.pressedSurface
                            : (folderMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface)
                        border.width: 1
                        border.color: Theme.border

                        Behavior on color { ColorAnimation { duration: 120 } }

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
                            onClicked: WallpaperService.chooseFolder()
                        }
                    }

                    // Folder / Reload
                    Rectangle {
                        id: reloadBtn
                        width: 36
                        height: 36
                        radius: 10
                        color: reloadMa.pressed
                            ? Theme.pressedSurface
                            : (reloadMa.containsMouse ? Theme.hoverSurface : Theme.pillSurface)
                        border.width: 1
                        border.color: Theme.border

                        Behavior on color { ColorAnimation { duration: 120 } }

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

                    // Search / Filename and folder
                    Rectangle {
                        id: searchBox
                        width: win.isCompact ? 264 : 320
                        height: 36
                        radius: 10
                        color: Theme.cardSurface
                        border.width: searchInput.activeFocus ? 1.5 : 1
                        border.color: searchInput.activeFocus ? Theme.focusRing : Theme.cardBorder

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
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: searchInput.text.length === 0 && !searchInput.inputMethodComposing
                                    text: "Search by filename or folder"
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
                                    if (searchInput.inputMethodComposing) { event.accepted = false; return; }
                                    if (win.stageState === "ready" && win.currentItem)
                                        win.applyAndClose(win.currentItem.path);
                                }
                                Keys.onEnterPressed: event => {
                                    if (searchInput.inputMethodComposing) { event.accepted = false; return; }
                                    if (win.stageState === "ready" && win.currentItem)
                                        win.applyAndClose(win.currentItem.path);
                                }
                                Keys.onEscapePressed: event => {
                                    if (searchInput.inputMethodComposing) { event.accepted = false; return; }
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
                        color: closeMa.pressed
                            ? Theme.pressedSurface
                            : (closeMa.containsMouse ? Theme.hoverSurface : Theme.pillSurface)
                        border.width: 1
                        border.color: Theme.border

                        Behavior on color { ColorAnimation { duration: 120 } }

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
                        return win.itemCount + (win.itemCount === 1 ? " image" : " images") + " · by name";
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
                visible: win.stageState === "ready" && status !== Image.Error
                anchors.fill: parent
                anchors.margins: 1
                clip: true
                source: (!win._reloadingPreview && win.stageState === "ready" && win.currentItem)
                    ? win.currentItem.fileUrl
                    : ""
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(1600, 900)
                cache: false
                asynchronous: true
                smooth: true
                layer.enabled: visible && status === Image.Ready
                layer.smooth: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: previewMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
            }

            MouseArea {
                visible: win.stageState === "ready" && previewImage.status !== Image.Error
                anchors.fill: parent
                onWheel: wheel => {
                    if (wheel.angleDelta.y > 0 || wheel.angleDelta.x > 0)
                        win.stepWheel(-1);
                    else
                        win.stepWheel(1);
                }
                onDoubleClicked: {
                    if (win.currentItem)
                        win.applyAndClose(win.currentItem.path);
                }
                onClicked: panelRoot.forceActiveFocus()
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
                visible: win.stageState === "ready" && previewImage.status === Image.Error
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
                            text: win.currentItem ? win.currentItem.name : ""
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

                Item { width: 1; height: 6 }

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
                visible: win.stageState === "empty"
                anchors.centerIn: parent
                spacing: 10

                LucideIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "image"
                    size: 28
                    color: Theme.fgMuted
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No images found"
                    font.family: Theme.fontJp
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Check the folder and its subfolders"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }

                Item { width: 1; height: 6 }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 12

                    StageActionButton {
                        width: 156
                        iconName: "refresh-cw"
                        label: "Reload"
                        onClicked: WallpaperService.refresh()
                    }

                    StageActionButton {
                        width: 156
                        iconName: "folder"
                        visible: !Config.wallpaperDirOverride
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

                Item { width: 1; height: 6 }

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
                visible: win.stageState === "folder_error"
                anchors.centerIn: parent
                spacing: 10

                LucideIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "alert-circle"
                    size: 28
                    color: Theme.criticalFg
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Could not read folder"
                    font.family: Theme.fontJp
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Theme.criticalFg
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: WallpaperService.folderErrorReason || "Check folder permissions"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }

                Item { width: 1; height: 6 }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 12

                    StageActionButton {
                        width: 156
                        iconName: "refresh-cw"
                        label: "Retry"
                        onClicked: WallpaperService.refresh()
                    }

                    StageActionButton {
                        width: 156
                        iconName: "folder"
                        visible: !Config.wallpaperDirOverride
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
                        text: (win.stageState === "ready" && win.currentItem) ? win.currentItem.name : ""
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
                            win.requestHoverTip(win.currentItem.name, win.currentItem.folder);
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

                Text {
                    visible: win.isCurrentApplyError
                    anchors.verticalCenter: parent.verticalCenter
                    text: WallpaperService.applyErrorReason || "Check the wallpaper service"
                    font.family: Theme.fontJp
                    font.pixelSize: 11
                    color: Theme.fgMuted
                }

                Rectangle {
                    id: statusPill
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

                    Behavior on color { ColorAnimation { duration: 120 } }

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
                                    return "Applied · All monitors";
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
                                win.applyAndClose(win.currentItem.path);
                        }
                    }
                }

                Rectangle {
                    visible: win.isCurrentApplyError
                    anchors.verticalCenter: parent.verticalCenter
                    height: 28
                    width: retryRow.implicitWidth + 20
                    radius: 8
                    color: retryApplyMa.pressed
                        ? Theme.pressedSurface
                        : (retryApplyMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface)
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
                                win.applyAndClose(win.currentItem.path);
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
            height: win.isCompact
                ? Math.min(230, Math.max(185, Math.round(win.height * 0.31)))
                : Math.min(350, Math.max(265, Math.round(win.height * 0.34)))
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
                radius: 16
                visible: false
                layer.enabled: true
                layer.smooth: true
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
                    readonly property bool isApplied: !!entry && !WallpaperService.mixedMonitors && WallpaperService.currentWallpaper === entry.path
                    readonly property bool isApplying: !!entry && WallpaperService.applying && WallpaperService.applyingPath === entry.path

                    // Rystal-shell revolver math: scale, horizontal spread, downward circular arc, 3D tilt
                    readonly property real cardScale: win._interp(dist, [1.06, 0.88, 0.75, 0.63, 0.52])
                    readonly property real horiz: dist <= 1.0
                        ? dist * coverflowStrip.step1X
                        : coverflowStrip.step1X + (dist - 1.0) * coverflowStrip.stepOuterX
                    readonly property real arcDrop: win._interp(dist, [
                        0.0,
                        coverflowStrip.height * 0.11,
                        coverflowStrip.height * 0.24,
                        coverflowStrip.height * 0.39,
                        coverflowStrip.height * 0.54
                    ])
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
                            axis { x: 0; y: 1; z: 0 }
                            angle: cfCard.wheelYawY
                        },
                        Rotation {
                            origin.x: cfCard.width * 0.5
                            origin.y: cfCard.height * 0.5
                            axis { x: 0; y: 0; z: 1 }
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
                        border.color: (cfCard.isCenter || cfCard.isApplied)
                            ? Theme.focusRing
                            : (cardMa.containsMouse ? Theme.withAlpha(Theme.accent, 0.65) : Theme.cardBorder)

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
                                layer.enabled: cfCard.inWindow && thumbImg.status === Image.Ready
                                layer.smooth: true
                                layer.effect: MultiEffect {
                                    maskEnabled: true
                                    maskSource: sharedCardMask
                                    maskThresholdMin: 0.5
                                    maskSpreadAtMin: 1.0
                                }

                                Image {
                                    id: thumbImg
                                    anchors.fill: parent
                                    source: cfCard.inWindow && cfCard.entry ? cfCard.entry.thumbUrl : ""
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize: Qt.size(520, 320)
                                    cache: true
                                    asynchronous: true
                                    smooth: true
                                }
                            }

                            // Subtle non-selected dim overlay matching inner image radius
                            Rectangle {
                                anchors.fill: parent
                                radius: 16
                                color: cfCard.isCenter ? "transparent" : Qt.rgba(0, 0, 0, cardMa.containsMouse ? 0.06 : 0.16)
                                Behavior on color { ColorAnimation { duration: 160 } }
                            }

                            LucideIcon {
                                visible: thumbImg.status === Image.Error
                                anchors.centerIn: parent
                                name: "image-off"
                                size: cfCard.isCenter ? 28 : 20
                                color: Theme.criticalFg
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
                                    win.requestHoverTip(cfCard.entry.name, cfCard.entry.folder);
                            }
                            onExited: win.hideHoverTip()
                            onClicked: {
                                panelRoot.forceActiveFocus();
                                if (cfCard.isCenter) {
                                    win.applyAndClose(cfCard.entry.path);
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
                    text: win.stageState === "ready" && win.itemCount > 0
                        ? ((win.selectedIndex + 1) + " / " + win.itemCount)
                        : "0 / 0"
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

            Behavior on color { ColorAnimation { duration: 170; easing.type: Easing.OutCubic } }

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
                    Behavior on y { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                }
                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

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
                                { ms: 0, label: "Auto" },
                                { ms: 1200, label: "1.2s" },
                                { ms: 1800, label: "1.8s" },
                                { ms: 2500, label: "2.5s" },
                                { ms: 3500, label: "3.5s" }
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
                                    onClicked: Config.saveSessionWallpaperTransition({ transitionDurationMs: modelData.ms })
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
                                    Keys.onTabPressed: event => { event.accepted = true; }
                                    Keys.onBacktabPressed: event => { event.accepted = true; }
                                    Keys.onEscapePressed: {
                                        if (text.length > 0)
                                            clear();
                                        else
                                            win.transitionPopupOpen = false;
                                    }
                                    Keys.onReturnPressed: {
                                        if (win.filteredTransitionOptions.length > 0) {
                                            Config.saveSessionWallpaperTransition({ transition: win.filteredTransitionOptions[0].id });
                                            win.transitionPopupOpen = false;
                                        }
                                    }
                                    Keys.onEnterPressed: {
                                        if (win.filteredTransitionOptions.length > 0) {
                                            Config.saveSessionWallpaperTransition({ transition: win.filteredTransitionOptions[0].id });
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
                                    color: parent.selected
                                        ? Theme.activeSurface
                                        : (optMa.containsMouse ? Theme.hoverSurface : "transparent")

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
                                            Config.saveSessionWallpaperTransition({ transition: modelData.id });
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
    }

    component BrowseNavButton: Rectangle {
        id: navBtn
        property string iconName: "chevron-left"
        signal clicked()

        width: 36
        height: 36
        radius: 10
        color: !enabled
            ? Theme.pillSurface
            : (navMa.pressed ? Theme.pressedSurface : (navMa.containsMouse ? Theme.hoverSurface : Theme.pillSurface))
        border.width: 1
        border.color: Theme.border
        opacity: enabled ? 1.0 : 0.42

        Behavior on color { ColorAnimation { duration: 120 } }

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
        signal clicked()

        height: 36
        radius: 10
        color: actMa.pressed
            ? Theme.pressedSurface
            : (actMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface)
        border.width: 1
        border.color: Theme.border

        Behavior on color { ColorAnimation { duration: 120 } }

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
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: actBtn.clicked()
        }
    }
}
