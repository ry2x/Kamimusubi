import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import Quickshell.Widgets
import "../../core"
import "../common"

// Penpot 35 / 37 / Tray Dark:
// 3 independent PanelWindows inside Scope:
// - Left-click bar Tray: [Tray List @10] -> [AppMenu @226] -> [SubMenu @482]
// - Right-click bar Tray: [Fcitx5 AppMenu @10] -> [SubMenu @266] (direct, close to bar)
Scope {
    id: root

    required property var screen

    property var activeMenuItem: null
    property var activeSubmenuEntry: null

    readonly property bool showTrayList: !ShellState.trayOpenFcitxMenu
    readonly property int appMenuLeft: showTrayList ? (10 + 208 + 8) : 10
    readonly property int subMenuLeft: appMenuLeft + 248 + 8

    readonly property var trayItems: SystemTray.items.values
    readonly property int itemCount: trayItems.length
    readonly property int visibleRows: Math.min(6, itemCount)
    readonly property int listHeight: itemCount > 0 ? (visibleRows * 34 - 2) : 64
    readonly property int trayCardHeight: listHeight + 52

    QsMenuOpener {
        id: appMenuOpener
        menu: (root.activeMenuItem && root.activeMenuItem.hasMenu) ? root.activeMenuItem.menu : null
    }

    QsMenuOpener {
        id: subMenuOpener
        menu: (root.activeSubmenuEntry && root.activeSubmenuEntry.hasChildren) ? root.activeSubmenuEntry : null
    }

    readonly property var appMenuEntries: appMenuOpener.children ? appMenuOpener.children.values : []
    readonly property var subMenuEntries: subMenuOpener.children ? subMenuOpener.children.values : []

    readonly property bool showAppMenu: !!(activeMenuItem && appMenuEntries.length > 0)
    readonly property bool showSubmenu: !!(showAppMenu && activeSubmenuEntry && subMenuEntries.length > 0)

    function itemName(item) {
        if (!item) return "Tray item";
        if (item.title && item.title.trim().length > 0) return item.title.trim();
        if (item.tooltipTitle && item.tooltipTitle.trim().length > 0) return item.tooltipTitle.trim();
        if (item.id && item.id.trim().length > 0) return item.id.trim();
        return "Tray item";
    }

    function findFcitxItem() {
        const items = SystemTray.items.values;
        for (let i = 0; i < items.length; i++) {
            const it = items[i];
            const hay = ((it.id || "") + " " + (it.title || "") + " " + (it.tooltipTitle || "")).toLowerCase();
            if (hay.indexOf("fcitx") >= 0 && it.hasMenu && it.menu)
                return it;
        }
        return null;
    }

    function syncInitialMenu() {
        if (ShellState.trayOpenFcitxMenu) {
            const fcitx = findFcitxItem();
            if (fcitx) {
                activeMenuItem = fcitx;
                activeSubmenuEntry = null;
            } else {
                // Fallback to Tray list if Fcitx5 isn't running
                ShellState.trayOpenFcitxMenu = false;
            }
        }
    }

    Component.onCompleted: syncInitialMenu()

    Connections {
        target: ShellState
        function onTrayOpenFcitxMenuChanged() {
            if (ShellState.trayOpenFcitxMenu) {
                root.syncInitialMenu();
            } else {
                root.activeMenuItem = null;
                root.activeSubmenuEntry = null;
            }
        }
    }

    function openItemMenu(item) {
        if (!item || !item.hasMenu || !item.menu)
            return;
        if (activeMenuItem === item) {
            activeMenuItem = null;
            activeSubmenuEntry = null;
        } else {
            activeMenuItem = item;
            activeSubmenuEntry = null;
        }
    }

    // Close entire Tray stack when clicking outside any Tray/Menu/Bar window
    HyprlandFocusGrab {
        active: !!(trayLoader.item || appMenuLoader.item || subMenuLoader.item)
        windows: ShellState.focusGrabWindows([trayLoader.item, appMenuLoader.item, subMenuLoader.item])
        onCleared: ShellState.closePanels()
    }

    // 1. Primary Tray List PanelWindow (shown on left-click only)
    LazyLoader {
        id: trayLoader
        active: root.showTrayList
        component: PanelWindow {
            screen: root.screen

            WlrLayershell.namespace: "kamimusubi-panel"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            anchors {
                left: true
                bottom: true
            }

            margins {
                left: 10
                bottom: 140
            }

            implicitWidth: 208
            implicitHeight: root.trayCardHeight
            exclusiveZone: 0
            color: "transparent"

            Rectangle {
                anchors.fill: parent
                radius: 14
                color: Theme.withAlpha(Theme.bgCard, Theme.panelOpacity)
                border.width: Theme.windowBorderWidth
                border.color: Theme.windowBorder
                focus: true

                Keys.onEscapePressed: {
                    if (root.activeSubmenuEntry)
                        root.activeSubmenuEntry = null;
                    else if (root.activeMenuItem)
                        root.activeMenuItem = null;
                    else
                        ShellState.closePanels();
                }

                Item {
                    anchors.fill: parent
                    anchors.margins: 10

                    // Header: "Tray" + count if > 6
                    Item {
                        id: header
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 24

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Tray"
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }

                        Text {
                            visible: root.itemCount > 6
                            anchors.right: parent.right
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(root.itemCount)
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                            color: Theme.fgMuted
                        }
                    }

                    // Empty state (Penpot 35)
                    Column {
                        visible: root.itemCount === 0
                        anchors.top: header.bottom
                        anchors.topMargin: 10
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 4

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: "No tray items"
                            font.family: Theme.fontJp
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Theme.fg
                        }

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: "Running tray apps will appear here"
                            wrapMode: Text.WordWrap
                            font.family: Theme.fontJp
                            font.pixelSize: 11
                            color: Theme.fgMuted
                        }
                    }

                    // Scrollable tray list (max 6 visible rows)
                    ListView {
                        id: trayList
                        visible: root.itemCount > 0
                        anchors.top: header.bottom
                        anchors.topMargin: 8
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        spacing: 2
                        clip: true
                        model: SystemTray.items
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            readonly property bool needsAttention: modelData.status === Status.NeedsAttention
                            readonly property bool isMenuOpen: root.activeMenuItem === modelData
                            readonly property string label: root.itemName(modelData)

                            width: trayList.width - (root.itemCount > 6 ? 6 : 0)
                            height: 32
                            radius: 6
                            color: rowMa.pressed
                                ? Theme.pressedSurface
                                : (isMenuOpen ? Theme.activeSurface : (rowMa.containsMouse ? Theme.hoverSurface : "transparent"))

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                spacing: 8

                                Item {
                                    width: 20
                                    height: 20
                                    anchors.verticalCenter: parent.verticalCenter

                                    IconImage {
                                        id: appImg
                                        anchors.fill: parent
                                        source: modelData.icon || ""
                                        implicitSize: 20
                                        asynchronous: true
                                        visible: status === Image.Ready
                                    }

                                    LucideIcon {
                                        anchors.centerIn: parent
                                        visible: !appImg.visible
                                        name: "app-window"
                                        size: 15
                                        color: Theme.fgMuted
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 28 - (row.needsAttention ? 10 : 0) - (modelData.hasMenu ? 14 : 0)
                                    text: row.label
                                    elide: Text.ElideRight
                                    font.family: Theme.fontJp
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: Theme.fg
                                }

                                Rectangle {
                                    visible: row.needsAttention
                                    width: 5
                                    height: 5
                                    radius: 2.5
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: Theme.accent
                                }

                                LucideIcon {
                                    visible: modelData.hasMenu
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "chevron-right"
                                    size: 12
                                    color: row.isMenuOpen ? Theme.accentSubtle : Theme.fgMuted
                                }
                            }

                            MouseArea {
                                id: rowMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton || modelData.onlyMenu) {
                                        if (modelData.hasMenu)
                                            root.openItemMenu(modelData);
                                        else
                                            modelData.secondaryActivate();
                                    } else if (mouse.button === Qt.MiddleButton) {
                                        modelData.secondaryActivate();
                                    } else {
                                        modelData.activate();
                                    }
                                }
                            }
                        }
                    }

                    // Thin 2px scrollbar indicator when > 6 items
                    Rectangle {
                        visible: root.itemCount > 6
                        anchors.right: parent.right
                        anchors.top: trayList.top
                        anchors.bottom: trayList.bottom
                        width: 2
                        radius: 1
                        color: Theme.border

                        Rectangle {
                            width: parent.width
                            radius: 1
                            color: Theme.fgMuted
                            height: Math.max(16, Math.round(parent.height * Math.min(1, trayList.visibleArea.heightRatio)))
                            y: Math.round(parent.height * Math.max(0, Math.min(1 - trayList.visibleArea.heightRatio, trayList.visibleArea.yPosition)))
                        }
                    }
                }
            }
        }
    }

    // 2. App-Provided DBusMenu PanelWindow (at left:10 on right-click, or left:226 beside Tray list)
    LazyLoader {
        id: appMenuLoader
        active: root.showAppMenu
        component: PanelWindow {
            screen: root.screen

            WlrLayershell.namespace: "kamimusubi-panel"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.showTrayList ? WlrKeyboardFocus.None : WlrKeyboardFocus.OnDemand

            anchors {
                left: true
                bottom: true
            }

            margins {
                left: root.appMenuLeft
                bottom: 140
            }

            implicitWidth: 248
            implicitHeight: appCard.implicitHeight
            exclusiveZone: 0
            color: "transparent"

            TrayMenuCard {
                id: appCard
                anchors.fill: parent
                focus: !root.showTrayList
                title: root.activeMenuItem ? root.itemName(root.activeMenuItem) : ""
                entries: root.appMenuEntries
                activeSubmenuEntry: root.activeSubmenuEntry
                onSubmenuRequested: entry => root.activeSubmenuEntry = entry
                onEntryTriggered: ShellState.closePanels()

                Keys.onEscapePressed: {
                    if (root.activeSubmenuEntry)
                        root.activeSubmenuEntry = null;
                    else
                        ShellState.closePanels();
                }
            }
        }
    }

    // 3. Cascading Submenu PanelWindow (right beside AppMenu)
    LazyLoader {
        id: subMenuLoader
        active: root.showSubmenu
        component: PanelWindow {
            screen: root.screen

            WlrLayershell.namespace: "kamimusubi-panel"
            WlrLayershell.layer: WlrLayer.Overlay

            anchors {
                left: true
                bottom: true
            }

            margins {
                left: root.subMenuLeft
                bottom: 140
            }

            implicitWidth: 248
            implicitHeight: subCard.implicitHeight
            exclusiveZone: 0
            color: "transparent"

            TrayMenuCard {
                id: subCard
                anchors.fill: parent
                title: root.activeSubmenuEntry ? (root.activeSubmenuEntry.text || "").replace(/&([^&])/g, "$1") : ""
                entries: root.subMenuEntries
                onEntryTriggered: ShellState.closePanels()
            }
        }
    }
}
