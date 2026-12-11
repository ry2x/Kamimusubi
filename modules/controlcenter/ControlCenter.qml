import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Wayland
import "../../core"
import "../../services"
import "../common"

// Penpot 04 / Control Center Dark (Boards 20 Home & Compact, 21, 23, 24, 25, 27, 38, 39, 40, 41, 43, 44, 45, 47)
PanelWindow {
    id: win

    // "home" | "wifi" | "bluetooth" | "power-profile" | "audio" | "display" | "media" | "resources" | "updates" | "battery" | "power" | "settings"
    property string subpage: ShellState.controlCenterSubpage
    property string _lastSubpage: subpage !== "home" ? subpage : ""
    readonly property string renderedSubpage: subpage !== "home" ? subpage : _lastSubpage
    property bool _ready: false
    // Floating popup overlay inside Control Center: "" | "media-source" | "audio-output" | "audio-input"
    property string activePopup: ""
    property string _lastAudioPopupMode: "output"
    property real popupAnchorY: 160

    onActivePopupChanged: {
        if (activePopup === "audio-output")
            _lastAudioPopupMode = "output";
        else if (activePopup === "audio-input")
            _lastAudioPopupMode = "input";
    }

    Component.onCompleted: Qt.callLater(() => { win._ready = true; })

    onSubpageChanged: {
        activePopup = "";
        if (subpage !== "home") {
            const switchedBetweenSubpages = _ready && _lastSubpage.length > 0 && _lastSubpage !== subpage && subpageFlick.opacity > 0.5;
            _lastSubpage = subpage;
            subpageFlick.contentY = 0;
            if (switchedBetweenSubpages)
                subpageSwapAnim.restart();
        }
        if (ShellState.controlCenterSubpage !== subpage)
            ShellState.controlCenterSubpage = subpage;
    }

    readonly property bool isCompact: height < 840

    Connections {
        target: ShellState
        function onControlCenterSubpageChanged() {
            win.subpage = ShellState.controlCenterSubpage;
        }
    }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool hasSink: !!(sink && sink.audio)
    readonly property bool isMuted: hasSink && sink.audio.muted
    readonly property real volume: (hasSink && !isNaN(sink.audio.volume)) ? sink.audio.volume : 0

    readonly property string wifiSubtitle: {
        if (!Networking.wifiEnabled)
            return "Off";
        const devs = Networking.devices.values;
        for (let i = 0; i < devs.length; i++) {
            if (devs[i].type === DeviceType.Wifi && devs[i].connected) {
                const nets = devs[i].networks ? devs[i].networks.values : [];
                for (let j = 0; j < nets.length; j++) {
                    if (nets[j].connected)
                        return nets[j].name;
                }
                return "Connected";
            }
        }
        return "Disconnected";
    }

    readonly property bool btEnabled: !!(Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled)
    readonly property string btSubtitle: {
        if (!btEnabled)
            return "Off";
        const devs = Bluetooth.devices.values;
        let connectedCount = 0;
        let firstName = "";
        for (let i = 0; i < devs.length; i++) {
            if (devs[i].connected) {
                connectedCount++;
                if (!firstName)
                    firstName = devs[i].name || "Connected";
            }
        }
        if (connectedCount > 1)
            return connectedCount + " connected";
        return connectedCount === 1 ? firstName : "On";
    }

    readonly property string powerProfileLabel: {
        const p = PowerProfiles.profile;
        if (p === PowerProfile.Performance) return "Performance";
        if (p === PowerProfile.PowerSaver) return "Power Saver";
        return "Balanced";
    }

    readonly property string powerProfileIcon: {
        const p = PowerProfiles.profile;
        if (p === PowerProfile.Performance) return "zap";
        if (p === PowerProfile.PowerSaver) return "leaf";
        return "gauge";
    }

    function cyclePowerProfile() {
        const p = PowerProfiles.profile;
        let next = PowerProfile.Balanced;
        if (p === PowerProfile.PowerSaver)
            next = PowerProfile.Balanced;
        else if (p === PowerProfile.Balanced)
            next = PowerProfiles.hasPerformanceProfile ? PowerProfile.Performance : PowerProfile.PowerSaver;
        else
            next = PowerProfile.PowerSaver;
        PowerProfiles.profile = next;
        const icon = next === PowerProfile.Performance ? "zap" : (next === PowerProfile.PowerSaver ? "leaf" : "gauge");
        const label = next === PowerProfile.Performance ? "Performance" : (next === PowerProfile.PowerSaver ? "Power Saver" : "Balanced");
        ShellState.showPowerProfileOsd(icon, label, next === PowerProfile.Performance);
    }

    PwObjectTracker {
        objects: win.sink ? [win.sink] : []
    }

    HyprlandFocusGrab {
        active: true
        windows: ShellState.focusGrabWindows([win])
        onCleared: ShellState.closePanels()
    }

    WlrLayershell.namespace: "kamimusubi-panel"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    readonly property int maxPanelHeight: screen ? Math.max(520, screen.height - 24) : 1000
    readonly property bool stretchFullHeight: maxPanelHeight <= 1040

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

    implicitWidth: 420
    implicitHeight: stretchFullHeight ? maxPanelHeight : Math.min(maxPanelHeight, 1018)
    exclusiveZone: 0
    color: "transparent"

    Rectangle {
        id: panel
        anchors.fill: parent
        radius: 20
        color: Theme.panelSurface
        border.width: 0
        clip: true
        focus: true

        Keys.onEscapePressed: {
            if (win.activePopup.length > 0)
                win.activePopup = "";
            else if (win.subpage !== "home")
                win.subpage = "home";
            else
                ShellState.closePanels();
        }

        // ============================================================
        // HOME VIEW (Penpot 20 Dark Home & Compact)
        // ============================================================
        Flickable {
            id: homeFlick
            visible: opacity > 0.01
            enabled: win.subpage === "home"
            opacity: win.subpage === "home" ? 1.0 : 0.0
            anchors.fill: parent
            anchors.margins: 16
            contentWidth: width
            contentHeight: homeColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            transform: Translate {
                x: win.subpage === "home" ? 0 : -28
                Behavior on x {
                    enabled: win._ready
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }
            }
            Behavior on opacity {
                enabled: win._ready
                NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
            }

            Column {
                id: homeColumn
                width: parent.width
                spacing: win.isCompact ? 8 : 10

                    // Header
                    Item {
                        width: parent.width
                        height: 50

                        Column {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                text: "Control Center"
                                font.family: Theme.fontUi
                                font.pixelSize: 21
                                font.weight: Font.DemiBold
                                color: Theme.fg
                            }

                            Text {
                                text: "Your everyday essentials."
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                color: Theme.fgMuted
                            }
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

                    // 2x2 Quick Controls (Wi-Fi, Bluetooth, Power Profile, Caffeine)
                    Grid {
                        width: parent.width
                        columns: 2
                        rowSpacing: 8
                        columnSpacing: 12

                        QuickToggle {
                            width: (parent.width - 12) / 2
                            title: "Wi-Fi"
                            subtitle: win.wifiSubtitle
                            iconName: Networking.wifiEnabled ? "wifi" : "wifi-off"
                            active: Networking.wifiEnabled
                            hasSubpage: true
                            onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
                            onOpenSubpage: win.subpage = "wifi"
                        }

                        QuickToggle {
                            width: (parent.width - 12) / 2
                            title: "Bluetooth"
                            subtitle: win.btSubtitle
                            iconName: win.btEnabled ? "bluetooth" : "bluetooth-off"
                            active: win.btEnabled
                            hasSubpage: true
                            onToggled: if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled
                            onOpenSubpage: win.subpage = "bluetooth"
                        }

                        QuickToggle {
                            width: (parent.width - 12) / 2
                            title: "Power Profile"
                            subtitle: win.powerProfileLabel
                            iconName: win.powerProfileIcon
                            active: PowerProfiles.profile === PowerProfile.Performance
                            secondaryActive: PowerProfiles.profile === PowerProfile.Balanced
                            hasSubpage: true
                            onToggled: win.cyclePowerProfile()
                            onOpenSubpage: win.subpage = "power-profile"
                        }

                        // Penpot 27: Caffeine 3-mode cycle (Active -> Remote -> Inactive -> Active)
                        QuickToggle {
                            width: (parent.width - 12) / 2
                            title: "Caffeine"
                            subtitle: ShellState.caffeineLabel
                            iconName: ShellState.caffeineIcon
                            active: ShellState.caffeineMode === "active"
                            secondaryActive: ShellState.caffeineMode === "remote"
                            hasSubpage: true
                            onToggled: ShellState.cycleCaffeineMode()
                            onOpenSubpage: win.subpage = "caffeine"
                        }
                    }

                    // Sound Slider (Penpot 21 / 43: keeps numeric % when muted, "—" when no output)
                    CapsuleSlider {
                        width: parent.width
                        compact: win.isCompact
                        label: "Sound"
                        iconName: (!win.hasSink || win.isMuted || win.volume === 0) ? "volume-x" : (win.volume < 0.4 ? "volume-1" : "volume-2")
                        muted: win.isMuted
                        disabled: !win.hasSink
                        value: win.volume
                        maxValue: 1.0
                        valueText: win.hasSink ? (Math.round(win.volume * 100) + "%") : "—"
                        onIconClicked: {
                            if (win.hasSink) {
                                win.sink.audio.muted = !win.sink.audio.muted;
                                ShellState.showVolumeOsd(win.sink.audio.volume, win.sink.audio.muted);
                            }
                        }
                        onMoved: v => {
                            if (win.hasSink) {
                                win.sink.audio.volume = v;
                                if (win.sink.audio.muted && v > 0)
                                    win.sink.audio.muted = false;
                                ShellState.showVolumeOsd(v, win.sink.audio.muted);
                            }
                        }
                        onDetailClicked: win.subpage = "audio"
                    }

                    // Brightness Slider (Home always adjusts all supported monitors; detail pill opens Display & Brightness subpage)
                    CapsuleSlider {
                        width: parent.width
                        compact: win.isCompact
                        label: "Brightness"
                        iconName: "sun"
                        iconInteractive: false
                        disabled: !BrightnessService.available
                        value: BrightnessService.allPercent / 100.0
                        maxValue: 1.0
                        valueText: BrightnessService.available ? (BrightnessService.allPercent + "%") : "—"
                        onMoved: v => {
                            const pct = Math.round(v * 100);
                            BrightnessService.setAllPercent(pct);
                            ShellState.showBrightnessOsd(pct);
                        }
                        onDetailClicked: win.subpage = "display"
                    }

                    // Media Card (Penpot 20 / 23 / 24: PipeWire FFT spectrum + floating source popup + details)
                    MediaCard {
                        width: parent.width
                        compact: win.isCompact
                        sourcePopupOpen: win.activePopup === "media-source"
                        onOpenDetails: win.subpage = "media"
                        onRequestSourcePopup: triggerBottomY => {
                            if (win.activePopup === "media-source") {
                                win.activePopup = "";
                            } else {
                                win.popupAnchorY = triggerBottomY;
                                win.activePopup = "media-source";
                            }
                        }
                    }

                    // Resources Summary (Penpot 20 / 25: 112px rings in Regular, 48px inline in Compact)
                    ResourceRingsCard {
                        width: parent.width
                        compact: win.isCompact
                        onClicked: win.subpage = "resources"
                    }

                    // System Updates Entry (Penpot 20 / 39 / 40: left-click opens Updates subpage, right-click launches updater directly)
                    Rectangle {
                        width: parent.width
                        height: win.isCompact ? 48 : 64
                        radius: 14
                        color: Theme.cardSurface
                        border.width: 1
                        border.color: Theme.cardBorder

                        MouseArea {
                            id: updMa
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    ShellState.closePanels();
                                    UpdatesService.launchUpdate();
                                } else {
                                    win.subpage = "updates";
                                }
                            }
                        }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 12
                            spacing: 12

                            Rectangle {
                                width: 36
                                height: 36
                                radius: 10
                                anchors.verticalCenter: parent.verticalCenter
                                color: UpdatesService.count > 0 ? Theme.accent : Theme.bgHover

                                LucideIcon {
                                    anchors.centerIn: parent
                                    name: "package"
                                    size: 18
                                    color: UpdatesService.count > 0 ? Theme.fgOnAccent : Theme.fgMuted
                                }
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 96
                                spacing: 1

                                Text {
                                    text: "System Updates"
                                    font.family: Theme.fontUi
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    color: Theme.fg
                                }

                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: {
                                        if (UpdatesService.checking)
                                            return "Checking…";
                                        if (UpdatesService.checkFailed)
                                            return "Could not check updates";
                                        if (UpdatesService.count > 0)
                                            return UpdatesService.count + (UpdatesService.count === 1 ? " update available" : " updates available");
                                        return "System is up to date";
                                    }
                                    font.family: Theme.fontJp
                                    font.pixelSize: 12
                                    color: UpdatesService.checkFailed
                                        ? Theme.criticalFg
                                        : (UpdatesService.count > 0 ? Theme.accentSubtle : Theme.fgMuted)
                                }
                            }

                            Rectangle {
                                width: 32
                                height: 32
                                radius: 9
                                anchors.verticalCenter: parent.verticalCenter
                                color: updActMa.containsMouse ? Theme.hoverSurface : Theme.bgHover

                                LucideIcon {
                                    visible: !UpdatesService.checking
                                    anchors.centerIn: parent
                                    name: UpdatesService.count > 0 ? "download" : "refresh-cw"
                                    size: 15
                                    color: Theme.fgMuted
                                }

                                LucideIcon {
                                    id: updActionSpinner
                                    visible: UpdatesService.checking
                                    anchors.centerIn: parent
                                    name: "refresh-cw"
                                    size: 15
                                    color: Theme.fgMuted

                                    NumberAnimation on rotation {
                                        from: 0
                                        to: 360
                                        duration: 900
                                        loops: Animation.Infinite
                                        running: updActionSpinner.visible
                                        onRunningChanged: if (!running) updActionSpinner.rotation = 0
                                    }
                                }

                                MouseArea {
                                    id: updActMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mouse => {
                                        if (mouse.button === Qt.RightButton) {
                                            ShellState.closePanels();
                                            UpdatesService.launchUpdate();
                                        } else if (UpdatesService.count > 0) {
                                            win.subpage = "updates";
                                        } else {
                                            UpdatesService.refresh();
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Active Recording Banner (Penpot 40: kept visible even in Compact mode!)
                    Rectangle {
                        visible: CaptureService.recording
                        width: parent.width
                        height: 64
                        radius: 14
                        color: Theme.withAlpha(Theme.danger, 0.20)
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.danger, 0.55)

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 12
                            spacing: 10

                            Rectangle {
                                width: 10
                                height: 10
                                radius: 5
                                anchors.verticalCenter: parent.verticalCenter
                                color: Theme.criticalFg
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(0, parent.width - 30 - stopRecBtn.width)
                                spacing: 2

                                Text {
                                    text: "Recording  " + CaptureService.elapsedPadded
                                    font.family: Theme.fontJp
                                    font.pixelSize: 14
                                    font.weight: Font.Bold
                                    color: Theme.criticalFg
                                }

                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: CaptureService.recordingTarget || "Screen recording"
                                    font.family: Theme.fontJp
                                    font.pixelSize: 11
                                    color: Theme.fgMuted
                                }
                            }

                            Rectangle {
                                id: stopRecBtn
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(114, Math.ceil(stopRecLbl.implicitWidth) + 22)
                                height: 34
                                radius: 9
                                color: stopRecMa.containsMouse ? Theme.withAlpha(Theme.danger, 0.9) : Theme.danger

                                Text {
                                    id: stopRecLbl
                                    anchors.centerIn: parent
                                    text: "Stop recording"
                                    font.family: Theme.fontJp
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: Theme.fgOnDanger
                                }

                                MouseArea {
                                    id: stopRecMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: CaptureService.stopRecord()
                                }
                            }
                        }
                    }

                    // Recording Save Failure Card (Penpot 45: separates recording state & file state)
                    Rectangle {
                        visible: CaptureService.saveError && !CaptureService.recording
                        width: parent.width
                        height: saveErrCol.implicitHeight + 24
                        radius: 14
                        color: "#442e35"
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.criticalFg, 0.45)

                        Column {
                            id: saveErrCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            spacing: 6

                            Row {
                                width: parent.width
                                spacing: 8

                                LucideIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "alert-circle"
                                    size: 16
                                    color: Theme.criticalFg
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 48
                                    text: "Could not save recording"
                                    font.family: Theme.fontJp
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    color: Theme.criticalFg
                                }

                                LucideIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "x"
                                    size: 15
                                    color: Theme.fgMuted

                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: CaptureService.clearSaveError()
                                    }
                                }
                            }

                            Text {
                                text: "Recording: " + (CaptureService.saveErrorRecordingState || "Stopped")
                                font.family: Theme.fontJp
                                font.pixelSize: 12
                                color: Theme.fg
                            }

                            Text {
                                text: "File: " + (CaptureService.saveErrorFileState || "Status unverified")
                                font.family: Theme.fontJp
                                font.pixelSize: 11
                                color: Theme.fgMuted
                            }

                            Rectangle {
                                width: parent.width
                                height: 32
                                radius: 8
                                color: openDirMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
                                border.width: 1
                                border.color: Theme.cardBorder

                                Text {
                                    anchors.centerIn: parent
                                    text: "Check output folder & recovery"
                                    font.family: Theme.fontJp
                                    font.pixelSize: 12
                                    color: Theme.fg
                                }

                                MouseArea {
                                    id: openDirMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        CaptureService.openOutputFolder();
                                        CaptureService.clearSaveError();
                                    }
                                }
                            }
                        }
                    }

                    // Capture Quick Actions (Penpot 20: Regular 156px Crop/Freeze/Monitor + Region/Monitor, Compact 48px)
                    Rectangle {
                        visible: !CaptureService.recording
                        width: parent.width
                        height: win.isCompact ? 48 : 156
                        radius: 14
                        color: Theme.cardSurface
                        border.width: 1
                        border.color: Theme.cardBorder

                        // Regular layout
                        Column {
                            visible: !win.isCompact
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            anchors.topMargin: 10
                            anchors.bottomMargin: 10
                            spacing: 8

                            Row {
                                spacing: 6

                                LucideIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "camera"
                                    size: 13
                                    color: Theme.fgMuted
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Screenshot"
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: Theme.fg
                                }
                            }

                            Row {
                                width: parent.width
                                spacing: 8

                                CaptureChip {
                                    width: (parent.width - 16) / 3
                                    iconName: "crop"
                                    label: "Crop"
                                    onClicked: CaptureService.screenshotRegion()
                                }

                                CaptureChip {
                                    width: (parent.width - 16) / 3
                                    iconName: "snowflake"
                                    label: "Freeze"
                                    onClicked: CaptureService.screenshotFreeze()
                                }

                                CaptureChip {
                                    width: (parent.width - 16) / 3
                                    iconName: "monitor"
                                    label: "Monitor"
                                    onClicked: CaptureService.screenshotFull()
                                }
                            }

                            Rectangle {
                                width: parent.width
                                height: 1
                                color: Theme.border
                            }

                            Row {
                                spacing: 6

                                LucideIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "video"
                                    size: 13
                                    color: Theme.fgMuted
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Screen Record"
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: Theme.fg
                                }
                            }

                            Row {
                                width: parent.width
                                spacing: 8

                                CaptureChip {
                                    width: (parent.width - 8) / 2
                                    iconName: "scan"
                                    label: "Region"
                                    onClicked: CaptureService.toggleRecord()
                                }

                                CaptureChip {
                                    width: (parent.width - 8) / 2
                                    iconName: "monitor"
                                    label: "Monitor"
                                    onClicked: CaptureService.startRecordMonitor()
                                }
                            }
                        }

                        // Compact layout
                        Row {
                            visible: win.isCompact
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 8

                            CaptureChip {
                                width: (parent.width - 8) / 2
                                height: 36
                                iconName: "camera"
                                label: "Screenshot"
                                onClicked: CaptureService.screenshotRegion()
                            }

                            CaptureChip {
                                width: (parent.width - 8) / 2
                                height: 36
                                iconName: "video"
                                label: "Record"
                                onClicked: CaptureService.toggleRecord()
                            }
                        }
                    }

                    // Footer Status (Penpot 20 / 41: Avatar + @user + OS + Uptime + conditional Battery + Settings & Power)
                    Rectangle {
                        width: parent.width
                        height: win.isCompact ? 76 : 88
                        radius: 14
                        color: Theme.cardSurface
                        border.width: 1
                        border.color: Theme.cardBorder

                        // Circular User Avatar (56x56 Regular / 48x48 Compact, uses Config.profileAvatarPath with initial fallback)
                        Rectangle {
                            id: avatarCircle
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: win.isCompact ? 48 : 56
                            height: win.isCompact ? 48 : 56
                            radius: width / 2
                            color: Theme.activeSurface
                            border.width: 1
                            border.color: Theme.cardBorder

                            Rectangle {
                                id: avatarMask
                                anchors.fill: parent
                                radius: width / 2
                                color: "#ffffff"
                                visible: false
                                layer.enabled: true
                            }

                            Item {
                                anchors.fill: parent
                                anchors.margins: 1
                                clip: true
                                visible: avatarImg.status === Image.Ready
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    maskEnabled: true
                                    maskSource: avatarMask
                                    maskThresholdMin: 0.5
                                    maskSpreadAtMin: 1.0
                                }

                                Image {
                                    id: avatarImg
                                    anchors.fill: parent
                                    source: Config.profileAvatarPath.length > 0 ? ("file://" + Config.profileAvatarPath) : ""
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize: Qt.size(112, 112)
                                    cache: false
                                    asynchronous: true
                                    smooth: true
                                }
                            }

                            Text {
                                visible: avatarImg.status !== Image.Ready
                                anchors.centerIn: parent
                                text: SystemMetrics.username.length > 0 ? SystemMetrics.username.charAt(0).toUpperCase() : "H"
                                font.family: Theme.fontUi
                                font.pixelSize: win.isCompact ? 18 : 22
                                font.weight: Font.Bold
                                color: Theme.accentSubtle
                            }
                        }

                        // User / Environment / Uptime
                        Column {
                            anchors.left: avatarCircle.right
                            anchors.leftMargin: 12
                            anchors.right: footerActions.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Row {
                                width: parent.width
                                spacing: 8

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Config.profileHandle.length > 0 ? Config.profileHandle : ("@" + SystemMetrics.username)
                                    font.family: Theme.fontUi
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    color: Theme.accentSubtle
                                }

                                // Penpot 41 / 42 / 44: Hardware-gated Battery pill
                                Rectangle {
                                    visible: BatteryService.hasBattery
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: batRow.implicitWidth + 14
                                    height: 24
                                    radius: 8
                                    color: batPillMa.containsMouse ? Theme.hoverSurface : Theme.bgElevated

                                    Row {
                                        id: batRow
                                        anchors.centerIn: parent
                                        spacing: 4

                                        LucideIcon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            name: BatteryService.iconName
                                            size: 13
                                            color: BatteryService.isLow ? Theme.criticalFg : Theme.fgMuted
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: BatteryService.percentText
                                            font.family: Theme.fontUi
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            color: BatteryService.isLow ? Theme.criticalFg : Theme.fgMuted
                                        }
                                    }

                                    MouseArea {
                                        id: batPillMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.subpage = "battery"
                                    }
                                }
                            }

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: Config.profileOs.length > 0 ? Config.profileOs : "Arch Linux · Hyprland"
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                color: Theme.fgMuted
                            }

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: SystemMetrics.uptimeText
                                font.family: Theme.fontUi
                                font.pixelSize: 11
                                color: Theme.fgMuted
                            }
                        }

                        // Right stacked Settings + Power buttons (Penpot 20: 36x36 r=10)
                        Column {
                            id: footerActions
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            IconButton {
                                width: 34
                                height: 34
                                radius: 10
                                iconName: "settings"
                                iconSize: 16
                                iconColor: Theme.fgMuted
                                baseColor: "transparent"
                                onClicked: win.subpage = "settings"
                            }

                            IconButton {
                                width: 34
                                height: 34
                                radius: 10
                                iconName: "power"
                                iconSize: 16
                                iconColor: Theme.fgMuted
                                baseColor: "transparent"
                                onClicked: win.subpage = "power"
                            }
                        }
                    }
            }
        }

        // ============================================================
        // SUBPAGES (Penpot 38, 39, 44, 47) — Directional Slide + Fade
        // ============================================================
        Flickable {
            id: subpageFlick
            property real swapOffsetX: 0

            visible: opacity > 0.01 && win.renderedSubpage.length > 0
            enabled: win.subpage !== "home"
            opacity: win.subpage !== "home" ? 1.0 : 0.0
            anchors.fill: parent
            anchors.margins: 16
            contentWidth: width
            contentHeight: subpageColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            transform: Translate {
                x: (win.subpage !== "home" ? 0 : 32) + subpageFlick.swapOffsetX
                Behavior on x {
                    enabled: win._ready
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }
            }
            Behavior on opacity {
                enabled: win._ready
                NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
            }

            ParallelAnimation {
                id: subpageSwapAnim
                NumberAnimation { target: subpageFlick; property: "swapOffsetX"; from: 22; to: 0; duration: 200; easing.type: Easing.OutCubic }
                NumberAnimation { target: subpageColumn; property: "opacity"; from: 0.35; to: 1.0; duration: 180; easing.type: Easing.OutCubic }
            }

            Column {
                id: subpageColumn
                width: parent.width
                spacing: win.isCompact ? 8 : 10

                WifiPage {
                    visible: win.renderedSubpage === "wifi"
                    width: parent.width
                    onBack: win.subpage = "home"
                }

                BluetoothPage {
                    visible: win.renderedSubpage === "bluetooth"
                    width: parent.width
                    onBack: win.subpage = "home"
                }

                PowerProfilePage {
                    visible: win.renderedSubpage === "power-profile"
                    width: parent.width
                    onBack: win.subpage = "home"
                }

                CaffeinePage {
                    visible: win.renderedSubpage === "caffeine"
                    width: parent.width
                    onBack: win.subpage = "home"
                }

                AudioPage {
                    visible: win.renderedSubpage === "audio"
                    width: parent.width
                    openPopupMode: win.activePopup === "audio-output" ? "output" : (win.activePopup === "audio-input" ? "input" : "")
                    onBack: win.subpage = "home"
                    onRequestDevicePopup: (mode, triggerBottomY) => {
                        const target = mode === "input" ? "audio-input" : "audio-output";
                        if (win.activePopup === target) {
                            win.activePopup = "";
                        } else {
                            win.popupAnchorY = triggerBottomY;
                            win.activePopup = target;
                        }
                    }
                }

                DisplayPage {
                    visible: win.renderedSubpage === "display"
                    width: parent.width
                    onBack: win.subpage = "home"
                }

                MediaPage {
                    visible: win.renderedSubpage === "media"
                    width: parent.width
                    sourcePopupOpen: win.activePopup === "media-source"
                    onBack: win.subpage = "home"
                    onRequestSourcePopup: triggerBottomY => {
                        if (win.activePopup === "media-source") {
                            win.activePopup = "";
                        } else {
                            win.popupAnchorY = triggerBottomY;
                            win.activePopup = "media-source";
                        }
                    }
                }

                ResourcesPage {
                    visible: win.renderedSubpage === "resources"
                    width: parent.width
                    onBack: win.subpage = "home"
                }

                UpdatesPage {
                    visible: win.renderedSubpage === "updates"
                    width: parent.width
                    onBack: win.subpage = "home"
                }

                BatteryPage {
                    visible: win.renderedSubpage === "battery"
                    width: parent.width
                    onBack: win.subpage = "home"
                }

                PowerPage {
                    visible: win.renderedSubpage === "power"
                    width: parent.width
                    onBack: win.subpage = "home"
                }

                SettingsPage {
                    visible: win.renderedSubpage === "settings"
                    width: parent.width
                    onBack: win.subpage = "home"
                }
            }
        }

        // ============================================================
        // Floating Popup Layer (Penpot 04-23 Media Source & 04-47 Audio Devices)
        // ============================================================
        Rectangle {
            id: popupScrim
            readonly property bool anyOpen: win.activePopup.length > 0
            visible: anyOpen || mediaSrcPop.opacity > 0.01 || audioDevPop.opacity > 0.01
            anchors.fill: parent
            radius: 20
            color: Qt.rgba(0, 0, 0, anyOpen ? 0.34 : 0.0)
            z: 100

            Behavior on color { ColorAnimation { duration: 170; easing.type: Easing.OutCubic } }

            // Click outside popup dismisses only the popup (keeps Control Center open)
            MouseArea {
                anchors.fill: parent
                enabled: popupScrim.anyOpen
                onClicked: win.activePopup = ""
            }

            // Penpot 04-23: Media Source Dropdown Popup (220px wide, right-aligned under trigger)
            MediaSourcePopup {
                id: mediaSrcPop
                readonly property bool isOpen: win.activePopup === "media-source"
                visible: opacity > 0.01
                enabled: isOpen
                anchors.right: parent.right
                anchors.rightMargin: 30
                y: Math.max(16, Math.min(panel.height - height - 16, win.popupAnchorY))
                opacity: isOpen ? 1.0 : 0.0
                scale: isOpen ? 1.0 : 0.94
                transformOrigin: Item.TopRight
                onDismissed: win.activePopup = ""

                transform: Translate {
                    y: mediaSrcPop.isOpen ? 0 : -10
                    Behavior on y { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                }
                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
            }

            // Penpot 04-47: Output / Input Audio Device Popup (388x356, searchable + scrollable)
            AudioDevicePopup {
                id: audioDevPop
                readonly property bool isOpen: win.activePopup === "audio-output" || win.activePopup === "audio-input"
                visible: opacity > 0.01
                enabled: isOpen
                anchors.horizontalCenter: parent.horizontalCenter
                mode: win._lastAudioPopupMode
                y: Math.max(64, Math.min(panel.height - height - 16, win.popupAnchorY))
                opacity: isOpen ? 1.0 : 0.0
                scale: isOpen ? 1.0 : 0.95
                transformOrigin: Item.Top
                onDismissed: win.activePopup = ""

                transform: Translate {
                    y: audioDevPop.isOpen ? 0 : -10
                    Behavior on y { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                }
                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
            }
        }
    }

    component CaptureChip: Rectangle {
        id: chip
        property string iconName: "camera"
        property string label: ""
        signal clicked()

        height: 32
        radius: 8
        color: chipMa.pressed
            ? Theme.pressedSurface
            : (chipMa.containsMouse ? Theme.hoverSurface : Theme.withAlpha(Theme.bgPanel, 0.42))
        border.width: 1
        border.color: Theme.cardBorder

        Behavior on color { ColorAnimation { duration: 120 } }

        Row {
            anchors.centerIn: parent
            spacing: 6

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: chip.iconName
                size: 14
                color: Theme.fgMuted
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.label
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Theme.fg
            }
        }

        MouseArea {
            id: chipMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }
}
