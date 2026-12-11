import QtQuick
import Quickshell
import Quickshell.Networking
import Quickshell.Wayland
import "../../core"
import "../../services"
import "../common"

// Penpot 02 / Statusbar & Tray (44px, single column, 3-tier height density: Regular / Compact / Minimal)
PanelWindow {
    id: win

    readonly property string monitorName: screen ? screen.name : ""
    readonly property string densityMode: {
        if (height < Config.minimalHeightThreshold) return "minimal";
        if (height < Config.regularHeightThreshold) return "compact";
        return "regular";
    }

    readonly property var wifiDevice: {
        const devs = Networking.devices.values;
        for (let i = 0; i < devs.length; i++) {
            if (devs[i].type === DeviceType.Wifi)
                return devs[i];
        }
        return null;
    }

    readonly property bool hasWired: {
        const devs = Networking.devices.values;
        for (let i = 0; i < devs.length; i++) {
            if (devs[i].type === DeviceType.Wired && devs[i].connected)
                return true;
        }
        return false;
    }

    readonly property var connectedWifiNet: {
        if (!wifiDevice || !wifiDevice.connected || !wifiDevice.networks)
            return null;
        const nets = wifiDevice.networks.values;
        for (let i = 0; i < nets.length; i++) {
            if (nets[i].connected)
                return nets[i];
        }
        return null;
    }

    readonly property bool hasWifi: !!(wifiDevice && wifiDevice.connected)

    Component.onCompleted: ShellState.registerBarWindow(win)
    Component.onDestruction: ShellState.unregisterBarWindow(win)

    WlrLayershell.namespace: "kamimusubi-bar"
    WlrLayershell.layer: WlrLayer.Top

    // Native Wayland idle inhibitor only for Caffeine "active" (allow idle dim/lock/DPMS-off in "remote")
    IdleInhibitor {
        enabled: ShellState.caffeineMode === "active"
        window: win
    }

    anchors {
        left: true
        top: true
        bottom: true
    }

    margins {
        left: Config.barOuterMargin
        top: Config.barOuterMargin
        bottom: Config.barOuterMargin
    }

    implicitWidth: Config.barWidth
    exclusiveZone: Config.barWidth + Config.barOuterMargin
    color: "transparent"

    Rectangle {
        id: surface
        anchors.fill: parent
        radius: Config.barRadius
        color: Theme.panelSurface
        border.width: 0

        Item {
            anchors.fill: parent
            anchors.topMargin: 10
            anchors.bottomMargin: 10
            anchors.leftMargin: Config.barPadding
            anchors.rightMargin: Config.barPadding

            // Top: Navigation (Launcher, Workspaces, Scroll Position)
            Column {
                id: topSection
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: Config.barInnerWidth
                spacing: 8

                BarButton {
                    height: 32
                    active: ShellState.isPanelOpen("launcher")
                    tooltipScreen: win.monitorName
                    tooltipIcon: "layout-grid"
                    tooltipTitle: "Launcher"
                    tooltipBody: "Search apps & Google"
                    tooltipFooter: active ? "Click to close" : "Click to open launcher"
                    onClicked: ShellState.togglePanel("launcher", win.monitorName)

                    LucideIcon {
                        anchors.centerIn: parent
                        name: "layout-grid"
                        size: 18
                        color: parent.active ? Theme.fg : Theme.fgMuted
                    }
                }

                Workspaces {
                    monitorName: win.monitorName
                    densityMode: win.densityMode
                }

                ScrollIndicator {
                    monitorName: win.monitorName
                }
            }

            // Middle: Context (scrollable fallback on ultra-short screens per Penpot 34)
            Flickable {
                id: midFlick
                anchors.top: topSection.bottom
                anchors.topMargin: 8
                anchors.bottom: bottomSection.top
                anchors.bottomMargin: 8
                anchors.horizontalCenter: parent.horizontalCenter
                width: Config.barInnerWidth
                contentWidth: width
                contentHeight: midSection.implicitHeight
                clip: true
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: midSection
                    width: parent.width
                    y: Math.max(0, Math.round((midFlick.height - implicitHeight) / 2))
                    spacing: win.densityMode === "regular" ? 10 : 6

                    // Weather (Regular only)
                    BarButton {
                        visible: win.densityMode === "regular"
                        height: 50
                        tooltipScreen: win.monitorName
                        tooltipIcon: WeatherService.iconName
                        tooltipTitle: "Weather"
                        tooltipBody: {
                            if (WeatherService.loading && !WeatherService.available)
                                return "Fetching weather…";
                            if (!WeatherService.available)
                                return "Weather unavailable\nCheck your network connection";
                            const staleNote = WeatherService.stale ? " · Stale" : "";
                            return WeatherService.description + " · " + WeatherService.tempText + staleNote + "\n"
                                + WeatherService.region + " · " + WeatherService.ageLabel();
                        }
                        tooltipFooter: "Click for details & refresh"
                        onClicked: ShellState.togglePanel("notifications", win.monitorName)

                        Column {
                            anchors.centerIn: parent
                            spacing: 4

                            LucideIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                name: WeatherService.iconName
                                size: 18
                                color: WeatherService.stale || !WeatherService.available ? Theme.fgMuted : Theme.fg
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: WeatherService.tempText
                                font.family: Theme.fontUi
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: WeatherService.stale || !WeatherService.available ? Theme.fgMuted : Theme.fg
                            }
                        }
                    }

                    // Clock & Date Pill
                    ClockPill {
                        anchors.horizontalCenter: parent.horizontalCenter
                        monitorName: win.monitorName
                        densityMode: win.densityMode
                    }

                    // Panels: Notifications, Control Center, Wallpaper
                    Column {
                        width: Config.barInnerWidth
                        spacing: 4

                        // Notifications (Regular & Compact)
                        BarButton {
                            visible: win.densityMode !== "minimal"
                            height: 40
                            radius: 10
                            active: ShellState.isPanelOpen("notifications")
                            tooltipScreen: win.monitorName
                            tooltipIcon: ShellState.dndEnabled ? "bell-off" : "bell"
                            tooltipTitle: "Notifications"
                            tooltipBody: (ShellState.unreadNotifications > 0
                                ? (ShellState.unreadNotifications + " unread")
                                : "No unread notifications")
                                + "\n" + (ShellState.dndEnabled ? "Do Not Disturb: On" : "Do Not Disturb: Off")
                            tooltipFooter: active ? "Click to close" : "Click to open Notification Center"
                            onClicked: ShellState.togglePanel("notifications", win.monitorName)

                            DndBellIcon {
                                anchors.centerIn: parent
                                muted: ShellState.dndEnabled
                                size: 20
                                color: parent.active ? Theme.fg : Theme.fgMuted
                            }

                            // Penpot 31: Show unread dot EVEN when DND is active (DND＋未読)
                            Rectangle {
                                visible: ShellState.unreadNotifications > 0
                                width: 5
                                height: 5
                                radius: 2.5
                                color: Theme.accent
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.topMargin: 8
                                anchors.rightMargin: 8
                            }
                        }

                        // Control Center (always visible across all 3 tiers)
                        BarButton {
                            height: 40
                            radius: 10
                            active: ShellState.isPanelOpen("control-center")
                                && !(win.densityMode === "regular" && (ShellState.controlCenterSubpage === "wifi" || ShellState.controlCenterSubpage === "updates"))
                            tooltipScreen: win.monitorName
                            tooltipIcon: "sliders-horizontal"
                            tooltipTitle: "Control Center"
                            tooltipBody: active ? "Open" : "Wi-Fi · Bluetooth · Audio · Media"
                            tooltipFooter: active ? "Click to close" : "Click to open"
                            onClicked: ShellState.togglePanel("control-center", win.monitorName)

                            LucideIcon {
                                anchors.centerIn: parent
                                name: "sliders-horizontal"
                                size: 20
                                color: parent.active ? Theme.fg : Theme.fgMuted
                            }
                        }

                        // Wallpaper selector (Regular only)
                        BarButton {
                            visible: win.densityMode === "regular"
                            height: 40
                            radius: 10
                            active: ShellState.isPanelOpen("wallpaper")
                            tooltipScreen: win.monitorName
                            tooltipIcon: "image"
                            tooltipTitle: "Wallpaper"
                            tooltipBody: "Wallpaper selector"
                            tooltipFooter: active ? "Click to close" : "Click to choose wallpaper"
                            onClicked: ShellState.togglePanel("wallpaper", win.monitorName)

                            LucideIcon {
                                anchors.centerIn: parent
                                name: "image"
                                size: 20
                                color: parent.active ? Theme.fg : Theme.fgMuted
                            }
                        }
                    }

                    // Connectivity: Wi-Fi & Bluetooth separate single-column square rows (Regular only)
                    Column {
                        visible: win.densityMode === "regular"
                        width: Config.barInnerWidth
                        spacing: 4

                        BarButton {
                            height: 36
                            radius: 8
                            active: ShellState.isPanelOpen("control-center") && ShellState.controlCenterSubpage === "wifi"
                            tooltipScreen: win.monitorName
                            tooltipIcon: win.hasWired ? "ethernet-port" : (Networking.wifiEnabled ? "wifi" : "wifi-off")
                            tooltipTitle: win.hasWired ? "Ethernet" : "Wi-Fi"
                            tooltipBody: {
                                if (win.hasWired)
                                    return "Connected to wired network";
                                if (!Networking.wifiEnabled)
                                    return "Wi-Fi is off";
                                if (win.connectedWifiNet)
                                    return win.connectedWifiNet.name + "\nConnected · Signal " + Math.round((win.connectedWifiNet.signalStrength || 0) * 100) + "%";
                                return "Disconnected";
                            }
                            tooltipFooter: "Click for Wi-Fi settings"
                            onClicked: ShellState.openControlCenterSubpage("wifi", win.monitorName)

                            LucideIcon {
                                anchors.centerIn: parent
                                name: win.hasWired ? "ethernet-port" : (win.hasWifi ? "wifi" : "wifi-off")
                                size: 16
                                color: (win.hasWired || win.hasWifi) ? Theme.fg : Theme.fgMuted
                            }
                        }

                        // System Updates (Left-click: Updates subpage · Right-click: Direct updater + auto-reload)
                        BarButton {
                            height: 36
                            radius: 8
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            active: ShellState.isPanelOpen("control-center") && ShellState.controlCenterSubpage === "updates"
                            tooltipScreen: win.monitorName
                            tooltipIcon: "package"
                            tooltipTitle: "System Updates"
                            tooltipBody: {
                                if (UpdatesService.checking)
                                    return "Checking for updates…";
                                if (UpdatesService.checkFailed)
                                    return "Could not check updates";
                                if (UpdatesService.count > 0) {
                                    const header = UpdatesService.count + (UpdatesService.count === 1 ? " update available" : " updates available");
                                    const preview = UpdatesService.packages.slice(0, 3).map(p => p.split(" ")[0]).join(", ");
                                    return preview ? (header + "\n" + preview + (UpdatesService.count > 3 ? "…" : "")) : header;
                                }
                                return "System is up to date" + (UpdatesService.lastCheckedText ? ("\nLast checked " + UpdatesService.lastCheckedText) : "");
                            }
                            tooltipFooter: "Left-click: Details · Right-click: Open updater"
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    ShellState.closePanels();
                                    UpdatesService.launchUpdate();
                                } else {
                                    ShellState.openControlCenterSubpage("updates", win.monitorName);
                                }
                            }

                            Column {
                                anchors.centerIn: parent
                                spacing: 2

                                LucideIcon {
                                    visible: !UpdatesService.checking
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    name: "package"
                                    size: 16
                                    color: parent.parent.active ? Theme.fg : Theme.fgMuted
                                }

                                LucideIcon {
                                    id: barUpdSpinner
                                    visible: UpdatesService.checking
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    name: "refresh-cw"
                                    size: 15
                                    color: Theme.fgMuted

                                    NumberAnimation on rotation {
                                        from: 0
                                        to: 360
                                        duration: 900
                                        loops: Animation.Infinite
                                        running: barUpdSpinner.visible
                                        onRunningChanged: if (!running) barUpdSpinner.rotation = 0
                                    }
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: UpdatesService.checking
                                        ? "…"
                                        : (UpdatesService.checkFailed ? "!" : String(UpdatesService.count))
                                    font.family: Theme.fontUi
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: UpdatesService.count > 0 ? Theme.fg : Theme.fgMuted
                                }
                            }
                        }
                    }
                }
            }

            // Bottom: System (Fixed Tray/Fcitx5, Recording, CPU/RAM/GPU, Volume, Battery)
            SystemGlance {
                id: bottomSection
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                monitorName: win.monitorName
                densityMode: win.densityMode
            }
        }
    }
}
