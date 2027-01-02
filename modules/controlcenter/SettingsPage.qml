pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "../../core"
import "../../services"
import "../common"

// Kamimusubi Settings Subpage (config.json editor, reload/theme refresh, Remote Desktop status, desktop settings launchers)
Column {
    id: root

    signal back

    property string feedbackText: ""
    property bool themeRefreshing: themeRefreshProc.running

    property bool reloading: false
    property var configResult: null
    property var themeResult: null

    function reloadSettings() {
        feedbackTimer.stop();
        feedbackText = "Reloading…";
        configResult = null;
        themeResult = null;
        reloading = true;
        Config.reload();
        Theme.reload();
    }

    function finishReload() {
        if (configResult === null || themeResult === null)
            return;
        reloading = false;
        if (configResult && themeResult)
            showFeedback("Configuration reloaded");
        else if (!configResult && !themeResult)
            showFeedback("Failed to load config and theme");
        else
            showFeedback(configResult ? "Failed to load theme.json" : "Failed to load config.json");
    }

    Connections {
        target: Config
        enabled: root.reloading
        function onLoadFinished(success) {
            root.configResult = success;
            root.finishReload();
        }
    }

    Connections {
        target: Theme
        enabled: root.reloading
        function onLoadFinished(success) {
            root.themeResult = success;
            root.finishReload();
        }
    }

    function showFeedback(msg) {
        feedbackText = msg;
        feedbackTimer.restart();
    }

    Timer {
        id: feedbackTimer
        interval: 2600
        repeat: false
        onTriggered: root.feedbackText = ""
    }

    Process {
        id: themeRefreshProc
        command: ["mikahayahi", "theme", "refresh"]
        running: false
        onExited: code => {
            if (code === 0) {
                Theme.reload();
                root.showFeedback("Theme refreshed");
            } else {
                root.showFeedback("Theme refresh failed");
            }
        }
    }

    spacing: 10

    // Header
    Row {
        width: parent.width
        spacing: 10

        IconButton {
            iconName: "chevron-left"
            onClicked: root.back()
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 52
            Text {
                text: "Settings"
                font.family: Theme.fontJp
                font.pixelSize: 19
                font.weight: Font.DemiBold
                color: Theme.fg
            }
            Text {
                text: root.feedbackText.length > 0 ? root.feedbackText : "Kamimusubi & desktop tools"
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: root.feedbackText.length > 0 ? Theme.accentSubtle : Theme.fgMuted
            }
        }
    }

    // Shell Configuration & Theme Card
    Text {
        text: "Shell & Theme"
        font.family: Theme.fontJp
        font.pixelSize: 13
        font.weight: Font.DemiBold
        color: Theme.fgMuted
    }

    Rectangle {
        width: parent.width
        height: shellCol.implicitHeight + 16
        radius: 14
        color: Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Column {
            id: shellCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            spacing: 4

            // Edit config.json
            Rectangle {
                width: parent.width
                height: 48
                radius: 10
                color: editCfgMa.containsMouse ? Theme.hoverSurface : "transparent"

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    LucideIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "file-text"
                        size: 16
                        color: Theme.accentSubtle
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 56
                        spacing: 1
                        Text {
                            text: "Edit config.json"
                            font.family: Theme.fontJp
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }
                        Text {
                            width: parent.width
                            elide: Text.ElideMiddle
                            text: Config.configPath
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                            color: Theme.fgMuted
                        }
                    }

                    LucideIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "external-link"
                        size: 14
                        color: Theme.fgMuted
                    }
                }

                MouseArea {
                    id: editCfgMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ShellState.closePanels();
                        Config.launchApp(["bash", "-c", "exec " + Config.appConfigEditor + ' "$1"', "--", Config.configPath]);
                    }
                }
            }

            // Reload config & theme
            Rectangle {
                width: parent.width
                height: 46
                radius: 10
                color: relCfgMa.containsMouse ? Theme.hoverSurface : "transparent"

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    LucideIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "refresh-cw"
                        size: 16
                        color: Theme.fgMuted
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 36
                        spacing: 1
                        Text {
                            text: "Reload config & theme"
                            font.family: Theme.fontJp
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: Theme.fg
                        }
                        Text {
                            text: "Apply latest config.json and theme.json"
                            font.family: Theme.fontJp
                            font.pixelSize: 11
                            color: Theme.fgMuted
                        }
                    }
                }

                MouseArea {
                    id: relCfgMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    enabled: !root.reloading
                    onClicked: {
                        root.reloadSettings();
                        WeatherService.refresh();
                    }
                }
            }

            // Refresh Matugen theme
            Rectangle {
                width: parent.width
                height: 46
                radius: 10
                color: matMa.containsMouse ? Theme.hoverSurface : "transparent"
                opacity: root.themeRefreshing ? 0.6 : 1.0

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    LucideIcon {
                        visible: !root.themeRefreshing
                        anchors.verticalCenter: parent.verticalCenter
                        name: "palette"
                        size: 16
                        color: Theme.fgMuted
                    }

                    LucideIcon {
                        id: themeSpinner
                        visible: root.themeRefreshing
                        anchors.verticalCenter: parent.verticalCenter
                        name: "refresh-cw"
                        size: 16
                        color: Theme.accentSubtle

                        NumberAnimation on rotation {
                            from: 0
                            to: 360
                            duration: 900
                            loops: Animation.Infinite
                            running: themeSpinner.visible
                            onRunningChanged: if (!running)
                                themeSpinner.rotation = 0
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 36
                        spacing: 1
                        Text {
                            text: root.themeRefreshing ? "Refreshing theme…" : "Regenerate theme palette"
                            font.family: Theme.fontJp
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: Theme.fg
                        }
                        Text {
                            text: "Run mikahayahi theme refresh from wallpaper"
                            font.family: Theme.fontJp
                            font.pixelSize: 11
                            color: Theme.fgMuted
                        }
                    }
                }

                MouseArea {
                    id: matMa
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !root.themeRefreshing
                    cursorShape: Qt.PointingHandCursor
                    onClicked: themeRefreshProc.running = true
                }
            }
        }
    }

    // Remote Desktop Status Card (RMT-1)
    Rectangle {
        width: parent.width
        height: 52
        radius: 12
        color: Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Row {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 10

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: "monitor"
                size: 16
                color: ShellState.remoteActive ? Theme.accentSubtle : Theme.fgMuted
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 110
                spacing: 1
                Text {
                    text: "Remote Display (" + Config.remoteOutputName + ")"
                    font.family: Theme.fontUi
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }
                Text {
                    text: ShellState.remoteActive ? "Virtual display active" : "Dormant until remote session starts"
                    font.family: Theme.fontJp
                    font.pixelSize: 11
                    color: Theme.fgMuted
                }
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(66, Math.ceil(rmtStatusLbl.implicitWidth) + 18)
                height: 24
                radius: 8
                color: ShellState.remoteActive ? Theme.activeSurface : Theme.bgElevated

                Text {
                    id: rmtStatusLbl
                    anchors.centerIn: parent
                    text: ShellState.remoteActive ? "Active" : "Dormant"
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    color: ShellState.remoteActive ? Theme.accentSubtle : Theme.fgMuted
                }
            }
        }
    }

    // External Desktop Settings Launchers (2-column grid)
    Text {
        text: "Desktop Apps"
        font.family: Theme.fontJp
        font.pixelSize: 13
        font.weight: Font.DemiBold
        color: Theme.fgMuted
    }

    Grid {
        width: parent.width
        columns: 2
        columnSpacing: 8
        rowSpacing: 8

        Repeater {
            model: [
                {
                    label: "GTK Look",
                    sub: "nwg-look",
                    icon: "palette",
                    cmd: Config.appGtkSettings
                },
                {
                    label: "Qt6 Style",
                    sub: "qt6ct",
                    icon: "sliders-horizontal",
                    cmd: Config.appQtSettings
                },
                {
                    label: "Audio Mixer",
                    sub: "Sound control",
                    icon: "volume-2",
                    cmd: Config.appAudioControl
                },
                {
                    label: "Bluetooth",
                    sub: "Device manager",
                    icon: "bluetooth",
                    cmd: Config.appBluetoothSettings
                },
                {
                    label: "Network",
                    sub: "Connections",
                    icon: "wifi",
                    cmd: Config.appWifiSettings
                },
                {
                    label: "System Monitor",
                    sub: "System usage",
                    icon: "activity",
                    cmd: Config.appSystemMonitor
                }
            ]

            delegate: Rectangle {
                id: appItem
                required property var modelData
                width: Math.floor((root.width - 8) / 2)
                height: 52
                radius: 12
                color: appMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
                border.width: 1
                border.color: Theme.cardBorder

                Behavior on color {
                    ColorAnimation {
                        duration: 90
                    }
                }

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    spacing: 10

                    LucideIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: appItem.modelData.icon
                        size: 16
                        color: Theme.fgMuted
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 44
                        spacing: 1
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: appItem.modelData.label
                            font.family: Theme.fontJp
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: Theme.fg
                        }
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: appItem.modelData.sub
                            font.family: Theme.fontJp
                            font.pixelSize: 11
                            color: Theme.fgMuted
                        }
                    }

                    LucideIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "external-link"
                        size: 12
                        color: Theme.fgMuted
                    }
                }

                MouseArea {
                    id: appMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ShellState.closePanels();
                        Config.launchCommand(appItem.modelData.cmd);
                    }
                }
            }
        }
    }
}
