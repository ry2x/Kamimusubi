import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../core"
import "../../services"
import "../common"

// Penpot 07 / Notifications Dark (NC / dark / all, compact, DND duration, details, settings, Today context)
// Same-app stacked groups inside Notification Center with smooth accordion unfold/fold & Column move transitions.
PanelWindow {
    id: win

    property string filterMode: "all"       // "all" | "unread"
    property string subview: "list"         // "list" | "settings" | "today"
    property int detailId: -1               // >= 0 when viewing expanded notification detail
    property bool dndPopupOpen: false
    property var expandedGroups: ({})       // { "today:AppName": true }

    readonly property bool showContext: screen ? (screen.width >= 1150) : true
    readonly property int maxPanelHeight: screen ? Math.max(520, screen.height - 24) : 1000
    readonly property bool stretchFullHeight: maxPanelHeight <= 1040

    readonly property var filteredItems: {
        const all = NotificationService.items;
        if (filterMode === "unread")
            return all.filter(it => it.unread);
        return all;
    }

    function _groupByApp(sectionKey, list) {
        const order = [];
        const buckets = {};
        for (let i = 0; i < list.length; i++) {
            const it = list[i];
            const app = it.appName || "Notification";
            if (!buckets[app]) {
                buckets[app] = [];
                order.push(app);
            }
            buckets[app].push(it);
        }
        const groups = [];
        for (let i = 0; i < order.length; i++) {
            const app = order[i];
            groups.push({
                groupKey: sectionKey + ":" + app,
                appName: app,
                entries: buckets[app]
            });
        }
        return groups;
    }

    readonly property var todayGroups: _groupByApp("today", filteredItems.filter(it => NotificationService.isToday(it.timestamp)))
    readonly property var earlierGroups: _groupByApp("earlier", filteredItems.filter(it => !NotificationService.isToday(it.timestamp)))

    readonly property var detailEntry: {
        if (detailId < 0)
            return null;
        return NotificationService.items.find(it => it.id === detailId) || null;
    }

    function toggleGroup(groupKey) {
        const next = Object.assign({}, expandedGroups);
        next[groupKey] = !next[groupKey];
        expandedGroups = next;
    }

    function isGroupExpanded(groupKey) {
        return !!expandedGroups[groupKey];
    }

    function removeGroup(entries) {
        if (!entries || entries.length === 0)
            return;
        NotificationService.removeItems(entries.map(e => e.id));
    }

    onDetailEntryChanged: {
        if (detailId >= 0 && !detailEntry)
            detailId = -1;
    }
    onSubviewChanged: dndPopupOpen = false

    HyprlandFocusGrab {
        active: true
        windows: ShellState.focusGrabWindows([win])
        onCleared: ShellState.closePanels()
    }

    WlrLayershell.namespace: "kamimusubi-panel"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    anchors {
        left: true
        top: true
        bottom: stretchFullHeight
    }

    margins {
        left: 12
        top: 12
        bottom: 12
    }

    implicitWidth: showContext ? (280 + 12 + 420) : 420
    implicitHeight: stretchFullHeight ? maxPanelHeight : Math.min(maxPanelHeight, 1000)
    exclusiveZone: 0
    color: "transparent"

    Item {
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: {
            if (win.dndPopupOpen)
                win.dndPopupOpen = false;
            else if (win.detailId >= 0)
                win.detailId = -1;
            else if (win.subview !== "list")
                win.subview = "list";
            else
                ShellState.closePanels();
        }

        // Left Context Column (Regular wide desktop)
        Flickable {
            id: ctxFlick
            visible: win.showContext
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 280
            contentWidth: width
            contentHeight: ctxCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ContextColumn {
                id: ctxCol
                width: parent.width
            }
        }

        // Right Notification Center Panel (420px, r=20)
        Rectangle {
            id: ncPanel
            anchors.left: win.showContext ? ctxFlick.right : parent.left
            anchors.leftMargin: win.showContext ? 12 : 0
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 420
            radius: 20
            color: Theme.panelSurface
            border.width: 0
            clip: true

            // ============================================================
            // SUBVIEW: SETTINGS
            // ============================================================
            Flickable {
                id: settingsFlick
                visible: opacity > 0.01
                enabled: win.subview === "settings"
                opacity: win.subview === "settings" ? 1.0 : 0.0
                anchors.fill: parent
                anchors.margins: 16
                contentWidth: width
                contentHeight: settingsPage.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                onEnabledChanged: if (enabled) contentY = 0

                transform: Translate {
                    x: win.subview === "settings" ? 0 : 32
                    Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                }
                Behavior on opacity { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

                NotificationSettingsPage {
                    id: settingsPage
                    width: parent.width
                    onBack: win.subview = "list"
                    onClosePanel: ShellState.closePanels()
                }
            }

            // ============================================================
            // SUBVIEW: COMPACT CONTEXT "TODAY"
            // ============================================================
            Item {
                visible: opacity > 0.01
                enabled: win.subview === "today"
                opacity: win.subview === "today" ? 1.0 : 0.0
                anchors.fill: parent
                anchors.margins: 16

                transform: Translate {
                    x: win.subview === "today" ? 0 : 32
                    Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                }
                Behavior on opacity { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

                Item {
                    id: todayHeader
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 44

                    IconButton {
                        id: todayBackBtn
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "chevron-left"
                        iconSize: 18
                        baseColor: "transparent"
                        onClicked: win.subview = "list"
                    }

                    Text {
                        anchors.left: todayBackBtn.right
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Today"
                        font.family: Theme.fontUi
                        font.pixelSize: 21
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    IconButton {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "x"
                        iconSize: 18
                        baseColor: Theme.pillSurface
                        onClicked: ShellState.closePanels()
                    }
                }

                Flickable {
                    anchors.top: todayHeader.bottom
                    anchors.topMargin: 12
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    contentWidth: width
                    contentHeight: compactCtx.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ContextColumn {
                        id: compactCtx
                        anchors.horizontalCenter: parent.horizontalCenter
                    }
                }
            }

            // ============================================================
            // MAIN LIST & INLINE DETAIL VIEW
            // ============================================================
            Item {
                visible: opacity > 0.01
                enabled: win.subview === "list"
                opacity: win.subview === "list" ? 1.0 : 0.0
                anchors.fill: parent
                anchors.margins: 16

                transform: Translate {
                    x: win.subview === "list" ? 0 : -28
                    Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                }
                Behavior on opacity { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

                // Header
                Item {
                    id: header
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 54

                    Column {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            text: "Notifications"
                            font.family: Theme.fontUi
                            font.pixelSize: 21
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }

                        Text {
                            text: NotificationService.items.length
                                + (NotificationService.items.length === 1 ? " notification · " : " notifications · ")
                                + NotificationService.unreadCount + " unread"
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            color: Theme.fgMuted
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        IconButton {
                            visible: !win.showContext
                            iconName: "calendar"
                            iconSize: 17
                            baseColor: Theme.pillSurface
                            onClicked: win.subview = "today"
                        }

                        IconButton {
                            iconName: "x"
                            iconSize: 18
                            baseColor: Theme.pillSurface
                            onClicked: ShellState.closePanels()
                        }
                    }
                }

                // Do Not Disturb card
                Rectangle {
                    id: dndCard
                    anchors.top: header.bottom
                    anchors.topMargin: 12
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 64
                    radius: 14
                    color: Theme.cardSurface
                    border.width: 1
                    border.color: ShellState.dndEnabled ? Theme.withAlpha(Theme.accent, 0.52) : Theme.cardBorder
                    Behavior on border.color { ColorAnimation { duration: 180 } }

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 10
                        spacing: 12

                        Rectangle {
                            id: dndBadge
                            width: 34
                            height: 34
                            radius: 17
                            anchors.verticalCenter: parent.verticalCenter
                            color: ShellState.dndEnabled ? Theme.accent : Theme.bgElevated
                            Behavior on color { ColorAnimation { duration: 180 } }

                            SequentialAnimation {
                                id: dndBadgePop
                                NumberAnimation { target: dndBadge; property: "scale"; to: 0.86; duration: 75; easing.type: Easing.OutQuad }
                                NumberAnimation { target: dndBadge; property: "scale"; to: 1.08; duration: 110; easing.type: Easing.OutBack }
                                NumberAnimation { target: dndBadge; property: "scale"; to: 1.0; duration: 110; easing.type: Easing.OutCubic }
                            }

                            DndBellIcon {
                                anchors.centerIn: parent
                                muted: ShellState.dndEnabled
                                size: 16
                                color: ShellState.dndEnabled ? Theme.fgOnAccent : Theme.fg
                            }

                            Connections {
                                target: ShellState
                                function onDndEnabledChanged() {
                                    dndBadgePop.stop();
                                    dndBadge.scale = 1.0;
                                    dndBadgePop.start();
                                }
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 94
                            spacing: 2

                            Text {
                                text: "Do Not Disturb"
                                font.family: Theme.fontUi
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Theme.fg
                            }

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: NotificationService.dndStatusText
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                color: ShellState.dndEnabled ? Theme.accentSubtle : Theme.fgMuted
                            }
                        }

                        Rectangle {
                            width: 34
                            height: 34
                            radius: 9
                            anchors.verticalCenter: parent.verticalCenter
                            color: (dndMenuMa.containsMouse || win.dndPopupOpen) ? Theme.hoverSurface : Theme.bgElevated
                            border.width: win.dndPopupOpen ? 1 : 0
                            border.color: Theme.focusRing
                            Behavior on color { ColorAnimation { duration: 120 } }

                            LucideIcon {
                                anchors.centerIn: parent
                                name: "chevron-down"
                                size: 15
                                color: Theme.fgMuted
                                rotation: win.dndPopupOpen ? 180 : 0
                                Behavior on rotation { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            }

                            MouseArea {
                                id: dndMenuMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.dndPopupOpen = !win.dndPopupOpen
                            }
                        }
                    }

                    MouseArea {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                        anchors.rightMargin: 52
                        cursorShape: Qt.PointingHandCursor
                        onClicked: NotificationService.toggleDnd()
                    }
                }

                // Filter segmented control with sliding active pill + Clear all
                Item {
                    id: filterBar
                    anchors.top: dndCard.bottom
                    anchors.topMargin: 12
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 36

                    Rectangle {
                        id: segBox
                        anchors.left: parent.left
                        width: 232
                        height: 36
                        radius: 10
                        color: Theme.cardSurface
                        border.width: 1
                        border.color: Theme.cardBorder

                        Rectangle {
                            y: 2
                            x: win.filterMode === "unread" ? (segBox.width / 2 + 1) : 2
                            width: (segBox.width - 6) / 2
                            height: segBox.height - 4
                            radius: 8
                            color: Theme.activeSurface

                            Behavior on x {
                                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                            }
                        }

                        Row {
                            anchors.fill: parent
                            anchors.margins: 2
                            spacing: 2

                            Repeater {
                                model: [
                                    { id: "all", label: "All  " + NotificationService.items.length, disabled: false },
                                    { id: "unread", label: "Unread  " + NotificationService.unreadCount, disabled: NotificationService.items.length === 0 }
                                ]

                                delegate: Item {
                                    required property var modelData
                                    readonly property bool selected: win.filterMode === modelData.id

                                    width: (parent.width - 2) / 2
                                    height: parent.height
                                    opacity: modelData.disabled && !selected ? 0.45 : 1.0

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 8
                                        color: (!selected && !modelData.disabled && tabMa.containsMouse) ? Theme.hoverSurface : "transparent"
                                        Behavior on color { ColorAnimation { duration: 110 } }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        font.family: Theme.fontUi
                                        font.pixelSize: 12
                                        font.weight: selected ? Font.DemiBold : Font.Medium
                                        color: selected ? Theme.accentSubtle : Theme.fgMuted
                                        Behavior on color { ColorAnimation { duration: 140 } }
                                    }

                                    MouseArea {
                                        id: tabMa
                                        anchors.fill: parent
                                        enabled: !modelData.disabled
                                        hoverEnabled: true
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            win.filterMode = modelData.id;
                                            win.detailId = -1;
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        anchors.right: parent.right
                        width: 112
                        height: 36
                        radius: 10
                        color: (NotificationService.items.length > 0 && clearMa.containsMouse)
                            ? Theme.hoverSurface
                            : Theme.cardSurface
                        border.width: 1
                        border.color: Theme.cardBorder
                        opacity: NotificationService.items.length > 0 ? 1.0 : 0.45
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Row {
                            anchors.centerIn: parent
                            spacing: 6
                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "trash-2"
                                size: 13
                                color: Theme.fgMuted
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Clear all"
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: Theme.fgMuted
                            }
                        }

                        MouseArea {
                            id: clearMa
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: NotificationService.items.length > 0
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                win.detailId = -1;
                                NotificationService.clearAll();
                            }
                        }
                    }
                }

                // 5-second Undo Clear Toast
                Rectangle {
                    id: undoToast
                    anchors.top: filterBar.bottom
                    anchors.topMargin: NotificationService.canUndoClear ? 10 : 0
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: NotificationService.canUndoClear ? 48 : 0
                    opacity: NotificationService.canUndoClear ? 1.0 : 0.0
                    visible: height > 1
                    radius: 12
                    color: Theme.activeSurface
                    border.width: NotificationService.canUndoClear ? 1 : 0
                    border.color: Theme.cardBorder
                    clip: true

                    Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    Behavior on anchors.topMargin { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 8

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 84
                            spacing: 1

                            Text {
                                text: NotificationService.undoClearedCount
                                    + (NotificationService.undoClearedCount === 1 ? " notification cleared" : " notifications cleared")
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: Theme.fg
                            }

                            Text {
                                text: "Undo is available for 5 seconds."
                                font.family: Theme.fontUi
                                font.pixelSize: 11
                                color: Theme.fgMuted
                            }
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 72
                            height: 30
                            radius: 8
                            color: undoMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
                            border.width: 1
                            border.color: Theme.cardBorder
                            Behavior on color { ColorAnimation { duration: 110 } }

                            Row {
                                anchors.centerIn: parent
                                spacing: 4
                                LucideIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "undo-2"
                                    size: 13
                                    color: Theme.accentSubtle
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Undo"
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: Theme.accentSubtle
                                }
                            }

                            MouseArea {
                                id: undoMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NotificationService.undoClear()
                            }
                        }
                    }
                }

                // History / Expanded Detail Viewport
                Item {
                    id: bodyArea
                    anchors.top: undoToast.bottom
                    anchors.topMargin: 12
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: footerDivider.top
                    anchors.bottomMargin: 10
                    clip: true

                    // Empty state
                    Item {
                        visible: opacity > 0.01 && !win.detailEntry
                        opacity: (win.filteredItems.length === 0 && !win.detailEntry) ? 1.0 : 0.0
                        anchors.fill: parent

                        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                        Column {
                            anchors.centerIn: parent
                            spacing: 10

                            DndBellIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                muted: ShellState.dndEnabled
                                size: 28
                                color: Theme.fgMuted
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: win.filterMode === "unread" ? "No unread notifications" : "All caught up"
                                font.family: Theme.fontUi
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                color: Theme.fg
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: ShellState.dndEnabled
                                    ? (NotificationService.prefAllowCriticalInDnd
                                       && (NotificationService.prefShowBanners || NotificationService.prefPlaySounds)
                                        ? "Only critical alerts can interrupt you."
                                        : "Banners and sounds are paused.")
                                    : "New notifications will appear here."
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                color: Theme.fgMuted
                            }
                        }
                    }

                    // Grouped Scrollable History (zero-overlap Accordion Groups + smooth Column move transition)
                    Flickable {
                        id: historyFlick
                        visible: opacity > 0.01
                        opacity: !win.detailEntry ? 1.0 : 0.0
                        anchors.fill: parent
                        contentWidth: width
                        contentHeight: historyCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                        Column {
                            id: historyCol
                            width: historyFlick.width
                            spacing: 10

                            move: Transition {
                                NumberAnimation {
                                    properties: "y"
                                    duration: 220
                                    easing.type: Easing.OutCubic
                                }
                            }

                            // TODAY section
                            Text {
                                visible: win.todayGroups.length > 0
                                text: "TODAY"
                                font.family: Theme.fontUi
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: Theme.fgMuted
                            }

                            Repeater {
                                model: win.todayGroups
                                delegate: NotificationGroup {
                                    required property var modelData
                                    width: historyCol.width
                                    group: modelData
                                    expanded: win.isGroupExpanded(modelData.groupKey)
                                    onToggleExpand: win.toggleGroup(modelData.groupKey)
                                    onClearGroup: win.removeGroup(modelData.entries)
                                    onOpenEntry: id => {
                                        NotificationService.markRead(id);
                                        win.detailId = id;
                                    }
                                    onDismissEntry: id => NotificationService.removeItem(id)
                                    onInvokeEntryAction: (id, actId) => NotificationService.invokeAction(id, actId)
                                }
                            }

                            // EARLIER section
                            Text {
                                visible: win.earlierGroups.length > 0
                                topPadding: win.todayGroups.length > 0 ? 6 : 0
                                text: "EARLIER"
                                font.family: Theme.fontUi
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: Theme.fgMuted
                            }

                            Repeater {
                                model: win.earlierGroups
                                delegate: NotificationGroup {
                                    required property var modelData
                                    width: historyCol.width
                                    group: modelData
                                    expanded: win.isGroupExpanded(modelData.groupKey)
                                    onToggleExpand: win.toggleGroup(modelData.groupKey)
                                    onClearGroup: win.removeGroup(modelData.entries)
                                    onOpenEntry: id => {
                                        NotificationService.markRead(id);
                                        win.detailId = id;
                                    }
                                    onDismissEntry: id => NotificationService.removeItem(id)
                                    onInvokeEntryAction: (id, actId) => NotificationService.invokeAction(id, actId)
                                }
                            }
                        }
                    }

                    // Inline Expanded Detail View
                    Flickable {
                        visible: opacity > 0.01
                        opacity: !!win.detailEntry ? 1.0 : 0.0
                        anchors.fill: parent
                        contentWidth: width
                        contentHeight: detailCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        transform: Translate {
                            x: !!win.detailEntry ? 0 : 24
                            Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        }
                        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                        Column {
                            id: detailCol
                            width: parent.width
                            spacing: 10

                            Rectangle {
                                width: parent.width
                                height: 36
                                radius: 10
                                color: colBtnMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
                                border.width: 1
                                border.color: Theme.cardBorder
                                Behavior on color { ColorAnimation { duration: 110 } }

                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    spacing: 6

                                    LucideIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: "chevron-left"
                                        size: 15
                                        color: Theme.accentSubtle
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Collapse details"
                                        font.family: Theme.fontUi
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        color: Theme.accentSubtle
                                    }
                                }

                                MouseArea {
                                    id: colBtnMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.detailId = -1
                                }
                            }

                            Loader {
                                active: !!win.detailEntry
                                width: parent.width
                                sourceComponent: NotificationCard {
                                    width: detailCol.width
                                    entry: win.detailEntry
                                    standalone: false
                                    expanded: true
                                    clickable: false
                                    onDismissed: {
                                        const id = win.detailEntry.id;
                                        win.detailId = -1;
                                        NotificationService.removeItem(id);
                                    }
                                    onActionTriggered: actId => NotificationService.invokeAction(win.detailEntry.id, actId)
                                }
                            }
                        }
                    }
                }

                // Footer policy + Settings button
                Rectangle {
                    id: footerDivider
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: footerRow.top
                    anchors.bottomMargin: 8
                    height: 1
                    color: Theme.border
                }

                Item {
                    id: footerRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 36

                    Text {
                        anchors.left: parent.left
                        anchors.right: prefBtn.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: "History stays here after banners fade"
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        color: Theme.fgMuted
                    }

                    IconButton {
                        id: prefBtn
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "settings"
                        iconSize: 17
                        iconColor: Theme.fgMuted
                        baseColor: "transparent"
                        onClicked: win.subview = "settings"
                    }
                }
            }

            // Floating DND Duration Popup
            Rectangle {
                visible: win.dndPopupOpen || dndPop.opacity > 0.01
                anchors.fill: parent
                radius: 20
                color: Qt.rgba(0, 0, 0, win.dndPopupOpen ? 0.30 : 0.0)
                z: 100

                Behavior on color { ColorAnimation { duration: 170; easing.type: Easing.OutCubic } }

                MouseArea {
                    anchors.fill: parent
                    enabled: win.dndPopupOpen
                    onClicked: win.dndPopupOpen = false
                }

                DndDurationPopup {
                    id: dndPop
                    visible: opacity > 0.01
                    enabled: win.dndPopupOpen
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    y: 152
                    opacity: win.dndPopupOpen ? 1.0 : 0.0
                    scale: win.dndPopupOpen ? 1.0 : 0.94
                    transformOrigin: Item.TopRight
                    onDismissed: win.dndPopupOpen = false

                    transform: Translate {
                        y: win.dndPopupOpen ? 0 : -10
                        Behavior on y { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                    }
                    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                }
            }
        }
    }
}
