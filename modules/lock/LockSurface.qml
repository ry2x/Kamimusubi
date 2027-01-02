pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../../services"
import "../common"

// Penpot 11 / Lock Screen Surface (QS / Dark + TIP / Dark, fully Matugen Theme-driven)
WlSessionLockSurface {
    id: surface

    required property var controller

    // Keep compositor backing surface opaque to prevent any black flash during ext-session-lock transitions
    color: Theme.bgPanel

    // Two-stage choreography:
    // Enter: darken backdrop scrim first -> then lift & fade foreground UI in
    // Exit:  lift & fade foreground UI out first -> then clear backdrop scrim back to wallpaper
    property real scrimOpacity: 0.0
    property real uiOpacity: 0.0
    property real uiScaleAnim: 0.97
    property real uiOffsetY: 16

    ParallelAnimation {
        id: surfaceEnterAnim
        NumberAnimation {
            target: surface
            property: "scrimOpacity"
            to: 1.0
            duration: 340
            easing.type: Easing.OutCubic
        }
        SequentialAnimation {
            PauseAnimation {
                duration: 140
            }
            ParallelAnimation {
                NumberAnimation {
                    target: surface
                    property: "uiOpacity"
                    to: 1.0
                    duration: 380
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: surface
                    property: "uiScaleAnim"
                    to: 1.0
                    duration: 420
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: surface
                    property: "uiOffsetY"
                    to: 0
                    duration: 420
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    ParallelAnimation {
        id: surfaceExitAnim
        NumberAnimation {
            target: surface
            property: "uiOpacity"
            to: 0.0
            duration: 240
            easing.type: Easing.InCubic
        }
        NumberAnimation {
            target: surface
            property: "uiScaleAnim"
            to: 1.02
            duration: 260
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: surface
            property: "uiOffsetY"
            to: -12
            duration: 260
            easing.type: Easing.InCubic
        }
        SequentialAnimation {
            PauseAnimation {
                duration: 100
            }
            NumberAnimation {
                target: surface
                property: "scrimOpacity"
                to: 0.0
                duration: 340
                easing.type: Easing.InOutCubic
            }
        }
    }

    // Proportional layout scale anchored to Penpot 1440x1024 artboard
    readonly property real uiScale: Math.max(0.76, Math.min(1.16, Math.min(width / 1440.0, height / 1024.0)))
    readonly property int padX: Math.round(70 * uiScale)
    readonly property int padTop: Math.round(46 * uiScale)
    readonly property int padBottom: Math.round(68 * uiScale)

    // Active hover tooltip: "" | "notifications" | "volume" | "wifi" | "battery"
    property string activeTip: ""
    property real tipAnchorX: 0

    // Shake offset on authentication failure & typing micro-bounce drivers
    property real shakeOffset: 0
    property int _lastPwLen: 0
    property real typingArcAngle: 0
    property real avatarBounceScale: 1.0
    property real lockIconBounceScale: 1.0
    property real lockIconTilt: 0

    Behavior on typingArcAngle {
        NumberAnimation {
            duration: 240
            easing.type: Easing.OutCubic
        }
    }

    SequentialAnimation {
        id: avatarBounceAnim
        NumberAnimation {
            target: surface
            property: "avatarBounceScale"
            to: 1.055
            duration: 65
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: surface
            property: "avatarBounceScale"
            to: 1.0
            duration: 150
            easing.type: Easing.OutBack
        }
    }

    ParallelAnimation {
        id: lockIconBounceAnim
        SequentialAnimation {
            NumberAnimation {
                target: surface
                property: "lockIconBounceScale"
                to: 1.18
                duration: 60
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: surface
                property: "lockIconBounceScale"
                to: 1.0
                duration: 140
                easing.type: Easing.OutBack
            }
        }
        SequentialAnimation {
            NumberAnimation {
                target: surface
                property: "lockIconTilt"
                to: -10
                duration: 60
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: surface
                property: "lockIconTilt"
                to: 0
                duration: 140
                easing.type: Easing.OutBack
            }
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    readonly property string timeStr: Qt.formatDateTime(clock.date, "HH:mm")
    readonly property string dateStr: Qt.formatDateTime(clock.date, "dddd, MMMM d")
    readonly property bool isNight: {
        const h = clock.date.getHours();
        return h < 6 || h >= 18;
    }
    readonly property string weatherIconName: (controller.weatherIconName === "sun" && isNight) ? "moon" : controller.weatherIconName

    readonly property string surfaceScreenName: surface.screen ? surface.screen.name : ""
    readonly property bool isPasswordMode: controller.mode === "password" && (controller.activePasswordScreen.length > 0 ? controller.activePasswordScreen === surfaceScreenName : (Quickshell.screens.length > 0 && surface.screen === Quickshell.screens[0]))
    readonly property bool isRetryState: controller.errorMessage.length > 0 && !controller.authenticating

    function fmtSec(s) {
        if (!s || isNaN(s) || s < 0)
            return "0:00";
        const total = Math.floor(s);
        const m = Math.floor(total / 60);
        const rem = total % 60;
        return m + ":" + String(rem).padStart(2, "0");
    }

    function showTip(name, item) {
        activeTip = name;
        if (item) {
            const pt = item.mapToItem(rootContainer, item.width / 2, 0);
            if (pt)
                tipAnchorX = pt.x;
        }
    }

    function hideTip(name) {
        if (activeTip === name)
            activeTip = "";
    }

    // Staggered Ambient <-> Password transition progress drivers (0.0 -> 1.0)
    property real unlockPromptProg: isPasswordMode ? 0.0 : 1.0
    property real authAvatarProg: isPasswordMode ? 1.0 : 0.0
    property real authUserProg: isPasswordMode ? 1.0 : 0.0
    property real authFieldProg: isPasswordMode ? 1.0 : 0.0
    property real authMetaProg: isPasswordMode ? 1.0 : 0.0

    ParallelAnimation {
        id: authEnterAnim
        NumberAnimation {
            target: surface
            property: "unlockPromptProg"
            to: 0.0
            duration: 180
            easing.type: Easing.InCubic
        }
        SequentialAnimation {
            PauseAnimation {
                duration: 25
            }
            NumberAnimation {
                target: surface
                property: "authAvatarProg"
                to: 1.0
                duration: 340
                easing.type: Easing.OutCubic
            }
        }
        SequentialAnimation {
            PauseAnimation {
                duration: 75
            }
            NumberAnimation {
                target: surface
                property: "authUserProg"
                to: 1.0
                duration: 280
                easing.type: Easing.OutCubic
            }
        }
        SequentialAnimation {
            PauseAnimation {
                duration: 115
            }
            NumberAnimation {
                target: surface
                property: "authFieldProg"
                to: 1.0
                duration: 320
                easing.type: Easing.OutCubic
            }
        }
        SequentialAnimation {
            PauseAnimation {
                duration: 165
            }
            NumberAnimation {
                target: surface
                property: "authMetaProg"
                to: 1.0
                duration: 260
                easing.type: Easing.OutCubic
            }
        }
    }

    ParallelAnimation {
        id: authExitAnim
        NumberAnimation {
            target: surface
            property: "authMetaProg"
            to: 0.0
            duration: 160
            easing.type: Easing.InCubic
        }
        NumberAnimation {
            target: surface
            property: "authFieldProg"
            to: 0.0
            duration: 190
            easing.type: Easing.InCubic
        }
        NumberAnimation {
            target: surface
            property: "authUserProg"
            to: 0.0
            duration: 190
            easing.type: Easing.InCubic
        }
        NumberAnimation {
            target: surface
            property: "authAvatarProg"
            to: 0.0
            duration: 210
            easing.type: Easing.InCubic
        }
        SequentialAnimation {
            PauseAnimation {
                duration: 70
            }
            NumberAnimation {
                target: surface
                property: "unlockPromptProg"
                to: 1.0
                duration: 280
                easing.type: Easing.OutCubic
            }
        }
    }

    SequentialAnimation {
        id: shakeAnim
        NumberAnimation {
            target: surface
            property: "shakeOffset"
            to: -12
            duration: 55
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: surface
            property: "shakeOffset"
            to: 12
            duration: 70
            easing.type: Easing.InOutCubic
        }
        NumberAnimation {
            target: surface
            property: "shakeOffset"
            to: -8
            duration: 65
            easing.type: Easing.InOutCubic
        }
        NumberAnimation {
            target: surface
            property: "shakeOffset"
            to: 8
            duration: 60
            easing.type: Easing.InOutCubic
        }
        NumberAnimation {
            target: surface
            property: "shakeOffset"
            to: 0
            duration: 55
            easing.type: Easing.OutCubic
        }
    }

    onIsPasswordModeChanged: {
        authEnterAnim.stop();
        authExitAnim.stop();
        if (isPasswordMode) {
            surface._lastPwLen = controller.password.length;
            surface.typingArcAngle = controller.password.length * 38;
            if (passwordInput.text !== controller.password)
                passwordInput.text = controller.password;
            authEnterAnim.start();
            Qt.callLater(() => {
                passwordInput.forceActiveFocus();
                passwordInput.cursorPosition = passwordInput.text.length;
            });
        } else {
            authExitAnim.start();
            Qt.callLater(() => {
                rootContainer.forceActiveFocus();
            });
        }
    }

    Connections {
        target: surface.controller
        function onShakeNonceChanged() {
            if (surface.isPasswordMode && surface.controller.shakeNonce > 0)
                shakeAnim.restart();
        }
        function onUnlockingChanged() {
            if (surface.controller.unlocking) {
                surfaceEnterAnim.stop();
                surfaceExitAnim.restart();
            }
        }
        function onPasswordChanged() {
            const len = surface.controller.password.length;
            const delta = len - surface._lastPwLen;
            surface._lastPwLen = len;
            if (!surface.isPasswordMode) {
                if (passwordInput.text !== surface.controller.password)
                    passwordInput.text = surface.controller.password;
                return;
            }
            if (len === 0) {
                surface.typingArcAngle = 0;
            } else if (delta !== 0) {
                surface.typingArcAngle += delta * 38;
                if (Math.abs(delta) <= 2) {
                    avatarBounceAnim.restart();
                    lockIconBounceAnim.restart();
                }
            }
            if (passwordInput.text !== surface.controller.password) {
                passwordInput.text = surface.controller.password;
                passwordInput.cursorPosition = passwordInput.text.length;
            }
        }
    }

    Component.onCompleted: {
        passwordInput.text = controller.password;
        surface._lastPwLen = controller.password.length;
        unlockPromptProg = isPasswordMode ? 0.0 : 1.0;
        authAvatarProg = isPasswordMode ? 1.0 : 0.0;
        authUserProg = isPasswordMode ? 1.0 : 0.0;
        authFieldProg = isPasswordMode ? 1.0 : 0.0;
        authMetaProg = isPasswordMode ? 1.0 : 0.0;
        surfaceEnterAnim.restart();
        if (isPasswordMode)
            Qt.callLater(() => {
                passwordInput.forceActiveFocus();
            });
        else
            Qt.callLater(() => {
                rootContainer.forceActiveFocus();
            });
    }

    Component.onDestruction: {
        controller.handleSurfaceDestroyed(surface.surfaceScreenName);
    }

    Item {
        id: rootContainer
        anchors.fill: parent
        focus: true

        HoverHandler {
            id: surfaceHover
            onHoveredChanged: {
                if (hovered && surface.controller.pointerTrackingArmed && surface.surfaceScreenName.length > 0)
                    surface.controller.pointerMovedScreen = surface.surfaceScreenName;
            }
            onPointChanged: {
                if (hovered && surface.controller.pointerTrackingArmed && surface.surfaceScreenName.length > 0)
                    surface.controller.pointerMovedScreen = surface.surfaceScreenName;
            }
        }

        Keys.onPressed: event => {
            if (surface.controller.authenticating || surface.controller.unlocking) {
                event.accepted = true;
                return;
            }
            if (surface.controller.mode !== "password") {
                // Ignore pure modifier presses so Shift/Ctrl/Super alone don't jump unexpectedly
                if (event.key === Qt.Key_Shift || event.key === Qt.Key_Control || event.key === Qt.Key_Alt || event.key === Qt.Key_Meta || event.key === Qt.Key_Super_L || event.key === Qt.Key_Super_R || event.key === Qt.Key_CapsLock || event.key === Qt.Key_NumLock || event.key === Qt.Key_Escape) {
                    return;
                }
                const target = surface.controller.resolveTargetScreen(surface.surfaceScreenName);
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    surface.controller.openPasswordMode("", target);
                    event.accepted = true;
                    return;
                }
                const hasCtrlOrAlt = (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) !== 0;
                const ch = (!hasCtrlOrAlt && event.text && event.text.length > 0 && event.text.charCodeAt(0) >= 32) ? event.text : "";
                surface.controller.openPasswordMode(ch, target);
                event.accepted = true;
                return;
            }

            // Password mode is already open (possibly on another monitor if pointer drifted here):
            // keep the password screen anchored to its opened monitor and forward keystrokes cleanly.
            if (surface.isPasswordMode && passwordInput.activeFocus)
                return;

            if (event.key === Qt.Key_Escape) {
                surface.controller.returnToAmbient();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                surface.controller.submitPassword();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Backspace) {
                if (event.modifiers & Qt.ControlModifier)
                    surface.controller.updatePassword("");
                else
                    surface.controller.backspacePassword();
                event.accepted = true;
                return;
            }
            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_U) {
                surface.controller.updatePassword("");
                event.accepted = true;
                return;
            }
            const hasCtrlOrAlt = (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) !== 0;
            if (!hasCtrlOrAlt && event.text && event.text.length > 0 && event.text.charCodeAt(0) >= 32) {
                surface.controller.appendPasswordChar(event.text);
                event.accepted = true;
            }
        }

        // ============================================================
        // Background: Active wallpaper + 3-layer Matugen contrast scrims
        // ============================================================
        Rectangle {
            anchors.fill: parent
            color: Theme.bgPanel
        }

        LockWallpaper {
            anchors.fill: parent
            monitor: surface.surfaceScreenName
            poster: surface.controller.wallpaperSource
            entry: surface.controller.wallpapers.forOutput(monitor)
            paused: surface.controller.wallpaperPaused
        }

        // Contrast scrims fade in on lock and clear back to the crisp wallpaper on unlock (never exposes black backing)
        Item {
            id: scrimLayer
            anchors.fill: parent
            opacity: surface.scrimOpacity

            // Layer 1: Left-to-right ambient contrast (Penpot Contrast / Dark)
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop {
                        position: 0.0
                        color: Theme.withAlpha(Theme.bgPanel, 0.88)
                    }
                    GradientStop {
                        position: 0.48
                        color: Theme.withAlpha(Theme.bgPanel, 0.62)
                    }
                    GradientStop {
                        position: 1.0
                        color: Theme.withAlpha(Theme.bgPanel, 0.24)
                    }
                }
            }

            // Layer 2: Lower edge contrast (Penpot Contrast / Lower edge)
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: parent.height * 0.42
                gradient: Gradient {
                    GradientStop {
                        position: 0.0
                        color: "transparent"
                    }
                    GradientStop {
                        position: 1.0
                        color: Theme.withAlpha(Theme.bgPanel, 0.72)
                    }
                }
            }

            // Layer 3: Upper status icon contrast (Penpot Contrast / System icons)
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: parent.height * 0.24
                gradient: Gradient {
                    GradientStop {
                        position: 0.0
                        color: Theme.withAlpha(Theme.bgPanel, 0.50)
                    }
                    GradientStop {
                        position: 1.0
                        color: "transparent"
                    }
                }
            }

            // Subtle focus dim when entering Password mode
            Rectangle {
                anchors.fill: parent
                color: Theme.withAlpha(Theme.bgPanel, surface.isPasswordMode ? 0.22 : 0.0)
                Behavior on color {
                    ColorAnimation {
                        duration: 240
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }

        // Click anywhere on empty background: open/move password screen on this monitor or re-focus input
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onClicked: {
                if (surface.isPasswordMode) {
                    passwordInput.forceActiveFocus();
                } else if (!surface.controller.authenticating && !surface.controller.unlocking) {
                    surface.controller.pointerMovedScreen = surface.surfaceScreenName;
                    surface.controller.openPasswordMode("", surface.surfaceScreenName);
                }
            }
        }

        // Foreground UI layer (fades and gently lifts independently of the persistent wallpaper)
        Item {
            id: uiLayer
            anchors.fill: parent
            opacity: surface.uiOpacity
            scale: surface.uiScaleAnim
            transform: Translate {
                y: surface.uiOffsetY
            }

            // ============================================================
            // Top Status Bar (Left: Locked + Notification count | Right: Volume, Wi-Fi, Battery)
            // ============================================================
            Item {
                id: topBar
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.topMargin: surface.padTop
                anchors.leftMargin: surface.padX
                anchors.rightMargin: surface.padX
                height: Math.round(44 * surface.uiScale)
                z: 20

                // Top-Left: Locked + optional notification count (hidden when 0 per GUIDE)
                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Math.round(14 * surface.uiScale)

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Math.round(10 * surface.uiScale)

                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "lock"
                            size: Math.round(18 * surface.uiScale)
                            color: Theme.fg
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Locked"
                            font.family: Theme.fontUi
                            font.pixelSize: Math.round(17 * surface.uiScale)
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }
                    }

                    Rectangle {
                        visible: surface.controller.notificationCount > 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: Math.round(18 * surface.uiScale)
                        color: Theme.withAlpha(Theme.fg, 0.35)
                    }

                    Rectangle {
                        id: notifPill
                        visible: surface.controller.notificationCount > 0
                        anchors.verticalCenter: parent.verticalCenter
                        height: Math.round(40 * surface.uiScale)
                        width: notifRow.implicitWidth + Math.round(20 * surface.uiScale)
                        radius: Math.round(10 * surface.uiScale)
                        color: notifMa.containsMouse ? Theme.withAlpha(Theme.fg, 0.08) : "transparent"

                        Behavior on color {
                            ColorAnimation {
                                duration: 120
                            }
                        }

                        Row {
                            id: notifRow
                            anchors.centerIn: parent
                            spacing: Math.round(9 * surface.uiScale)

                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "bell"
                                size: Math.round(18 * surface.uiScale)
                                color: Theme.fg
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: surface.controller.notificationCountText
                                font.family: Theme.fontUi
                                font.pixelSize: Math.round(17 * surface.uiScale)
                                font.weight: Font.Medium
                                color: Theme.fg
                            }
                        }

                        MouseArea {
                            id: notifMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.NoButton
                            onEntered: surface.showTip("notifications", notifPill)
                            onExited: surface.hideTip("notifications")
                        }
                    }
                }

                // Top-Right: Mic (interactive), Volume (interactive), Wi-Fi (hover only), Battery (hover only, auto-hidden on desktop)
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Math.round(6 * surface.uiScale)

                    // Microphone icon: hover tooltip (device name + level) + left-click mute toggle + wheel ±5%
                    Rectangle {
                        id: micBtn
                        visible: surface.controller.micAvailable
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.round(42 * surface.uiScale)
                        height: Math.round(42 * surface.uiScale)
                        radius: Math.round(10 * surface.uiScale)
                        color: micMa.containsMouse ? Theme.withAlpha(Theme.fg, 0.10) : "transparent"

                        Behavior on color {
                            ColorAnimation {
                                duration: 120
                            }
                        }

                        LucideIcon {
                            anchors.centerIn: parent
                            name: surface.controller.micMuted ? "mic-off" : "mic"
                            size: Math.round(19 * surface.uiScale)
                            color: surface.controller.micMuted ? Theme.fgMuted : Theme.fg
                        }

                        MouseArea {
                            id: micMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: surface.showTip("mic", micBtn)
                            onExited: surface.hideTip("mic")
                            onClicked: {
                                surface.controller.toggleMicMute();
                                if (surface.isPasswordMode)
                                    passwordInput.forceActiveFocus();
                            }
                            onWheel: wheel => {
                                if (wheel.angleDelta.y > 0)
                                    surface.controller.stepMicVolume(5);
                                else if (wheel.angleDelta.y < 0)
                                    surface.controller.stepMicVolume(-5);
                                surface.showTip("mic", micBtn);
                                wheel.accepted = true;
                            }
                        }
                    }

                    // Volume icon: hover tooltip + left-click mute toggle + wheel ±5% (0-150%)
                    Rectangle {
                        id: volBtn
                        visible: surface.controller.audioAvailable
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.round(42 * surface.uiScale)
                        height: Math.round(42 * surface.uiScale)
                        radius: Math.round(10 * surface.uiScale)
                        color: volMa.containsMouse ? Theme.withAlpha(Theme.fg, 0.10) : "transparent"

                        Behavior on color {
                            ColorAnimation {
                                duration: 120
                            }
                        }

                        LucideIcon {
                            anchors.centerIn: parent
                            name: (surface.controller.muted || surface.controller.volumePercent === 0) ? "volume-x" : (surface.controller.volumePercent < 40 ? "volume-1" : "volume-2")
                            size: Math.round(20 * surface.uiScale)
                            color: surface.controller.muted ? Theme.fgMuted : Theme.fg
                        }

                        MouseArea {
                            id: volMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: surface.showTip("volume", volBtn)
                            onExited: surface.hideTip("volume")
                            onClicked: {
                                surface.controller.toggleMute();
                                if (surface.isPasswordMode)
                                    passwordInput.forceActiveFocus();
                            }
                            onWheel: wheel => {
                                if (wheel.angleDelta.y > 0)
                                    surface.controller.stepVolume(5);
                                else if (wheel.angleDelta.y < 0)
                                    surface.controller.stepVolume(-5);
                                surface.showTip("volume", volBtn);
                                wheel.accepted = true;
                            }
                        }
                    }

                    // Wi-Fi icon: hover shows connection & signal strength only (no SSID)
                    Rectangle {
                        id: wifiBtn
                        visible: !!surface.controller.wifiDevice
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.round(42 * surface.uiScale)
                        height: Math.round(42 * surface.uiScale)
                        radius: Math.round(10 * surface.uiScale)
                        color: wifiMa.containsMouse ? Theme.withAlpha(Theme.fg, 0.08) : "transparent"

                        Behavior on color {
                            ColorAnimation {
                                duration: 120
                            }
                        }

                        LucideIcon {
                            anchors.centerIn: parent
                            name: surface.controller.wifiConnected ? "wifi" : "wifi-off"
                            size: Math.round(20 * surface.uiScale)
                            color: surface.controller.wifiConnected ? Theme.fg : Theme.fgMuted
                        }

                        MouseArea {
                            id: wifiMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.NoButton
                            onEntered: surface.showTip("wifi", wifiBtn)
                            onExited: surface.hideTip("wifi")
                        }
                    }

                    // Battery indicator: hover shows charge & estimated remaining time
                    Rectangle {
                        id: batBtn
                        visible: BatteryService.hasBattery && BatteryService.ready
                        anchors.verticalCenter: parent.verticalCenter
                        height: Math.round(42 * surface.uiScale)
                        width: batRow.implicitWidth + Math.round(18 * surface.uiScale)
                        radius: Math.round(10 * surface.uiScale)
                        color: batMa.containsMouse ? Theme.withAlpha(Theme.fg, 0.08) : "transparent"

                        Behavior on color {
                            ColorAnimation {
                                duration: 120
                            }
                        }

                        Row {
                            id: batRow
                            anchors.centerIn: parent
                            spacing: Math.round(8 * surface.uiScale)

                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: BatteryService.iconName
                                size: Math.round(21 * surface.uiScale)
                                color: BatteryService.isCritical ? Theme.danger : Theme.fg
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: BatteryService.percentText
                                font.family: Theme.fontUi
                                font.pixelSize: Math.round(17 * surface.uiScale)
                                font.weight: Font.DemiBold
                                color: BatteryService.isCritical ? Theme.danger : Theme.fg
                            }
                        }

                        MouseArea {
                            id: batMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.NoButton
                            onEntered: surface.showTip("battery", batBtn)
                            onExited: surface.hideTip("battery")
                        }
                    }
                }
            }

            // ============================================================
            // Lock Screen Hover Tooltip (Penpot TIP / Dark / Notifications, Mic, Volume, Muted, Wi-Fi, Battery)
            // ============================================================
            Rectangle {
                id: lockTooltip
                readonly property bool shown: surface.activeTip.length > 0
                readonly property bool isVolumeTip: surface.activeTip === "volume"
                readonly property bool isMicTip: surface.activeTip === "mic"
                readonly property bool hasLevelBar: isVolumeTip || isMicTip
                readonly property real levelFrac: isMicTip ? Math.max(0.0, Math.min(1.0, surface.controller.micVolume / 1.0)) : Math.max(0.0, Math.min(1.0, surface.controller.volume / 1.0))
                readonly property bool levelMuted: isMicTip ? surface.controller.micMuted : surface.controller.muted
                readonly property string tipIcon: {
                    if (surface.activeTip === "notifications")
                        return "bell";
                    if (surface.activeTip === "wifi")
                        return surface.controller.wifiConnected ? "wifi" : "wifi-off";
                    if (surface.activeTip === "battery")
                        return BatteryService.iconName;
                    if (surface.activeTip === "mic")
                        return surface.controller.micMuted ? "mic-off" : "mic";
                    if (surface.activeTip === "volume")
                        return (surface.controller.muted || surface.controller.volumePercent === 0) ? "volume-x" : "volume-2";
                    return "";
                }
                readonly property string tipTitle: {
                    if (surface.activeTip === "notifications")
                        return surface.controller.notificationCountText;
                    if (surface.activeTip === "wifi")
                        return surface.controller.wifiConnected ? "Wi-Fi connected" : "Wi-Fi disconnected";
                    if (surface.activeTip === "battery")
                        return "Battery  ·  " + BatteryService.percentText;
                    if (surface.activeTip === "mic")
                        return (surface.controller.micMuted ? "Mic muted" : "Microphone") + "  ·  " + surface.controller.micVolumePercent + "%";
                    if (surface.activeTip === "volume")
                        return (surface.controller.muted ? "Muted" : "Volume") + "  ·  " + surface.controller.volumePercent + "%";
                    return "";
                }
                readonly property string tipSubtitle: {
                    if (surface.activeTip === "mic")
                        return surface.controller.micDeviceName;
                    return "";
                }
                readonly property string tipDetail: {
                    if (surface.activeTip === "notifications")
                        return "Content hidden while locked";
                    if (surface.activeTip === "wifi")
                        return surface.controller.wifiConnected ? ("Signal strength  ·  " + surface.controller.wifiSignalLabel) : "Not connected";
                    if (surface.activeTip === "battery")
                        return surface.controller.batteryRemainingDetail;
                    if (surface.activeTip === "mic")
                        return surface.controller.micMuted ? "Scroll to adjust · Click to unmute" : "Scroll to adjust · Click to mute";
                    if (surface.activeTip === "volume")
                        return surface.controller.muted ? "Scroll to adjust · Click to unmute" : "Scroll to adjust · Click to mute";
                    return "";
                }

                visible: opacity > 0.01
                opacity: shown ? 1.0 : 0.0
                scale: shown ? 1.0 : 0.95
                z: 40

                width: Math.round(268 * surface.uiScale)
                height: tipCol.implicitHeight + Math.round(26 * surface.uiScale)
                x: Math.max(surface.padX, Math.min(rootContainer.width - width - surface.padX, Math.round(surface.tipAnchorX - width / 2)))
                y: topBar.y + topBar.height + Math.round(10 * surface.uiScale)
                radius: Math.round(16 * surface.uiScale)
                color: Theme.withAlpha(Theme.bgPanel, 0.96)
                border.width: 1
                border.color: Theme.cardBorder

                Behavior on opacity {
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: 160
                        easing.type: Easing.OutCubic
                    }
                }

                Column {
                    id: tipCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Math.round(18 * surface.uiScale)
                    anchors.rightMargin: Math.round(18 * surface.uiScale)
                    spacing: Math.round(8 * surface.uiScale)

                    Row {
                        width: parent.width
                        spacing: Math.round(10 * surface.uiScale)

                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: lockTooltip.tipIcon
                            size: Math.round(18 * surface.uiScale)
                            color: Theme.accentSubtle
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - Math.round(28 * surface.uiScale)
                            elide: Text.ElideRight
                            text: lockTooltip.tipTitle
                            font.family: Theme.fontUi
                            font.pixelSize: Math.round(15 * surface.uiScale)
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }
                    }

                    // Device name line (shown for Microphone popover)
                    Text {
                        visible: lockTooltip.tipSubtitle.length > 0
                        width: parent.width
                        elide: Text.ElideRight
                        text: lockTooltip.tipSubtitle
                        font.family: Theme.fontJp
                        font.pixelSize: Math.round(12 * surface.uiScale)
                        color: Theme.fgMuted
                    }

                    // Level bar (shown for Volume / Microphone tooltips; reflects 0..100% fill with soft mute tint)
                    Item {
                        visible: lockTooltip.hasLevelBar
                        width: parent.width
                        height: Math.round(10 * surface.uiScale)

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: Math.round(5 * surface.uiScale)
                            radius: Math.round(3 * surface.uiScale)
                            color: Theme.withAlpha(Theme.fgMuted, 0.22)

                            Rectangle {
                                width: Math.round(parent.width * lockTooltip.levelFrac)
                                height: parent.height
                                radius: parent.radius
                                color: lockTooltip.levelMuted ? Theme.withAlpha(Theme.fgMuted, 0.38) : Theme.accent
                                Behavior on width {
                                    NumberAnimation {
                                        duration: 90
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }

                            Rectangle {
                                readonly property real dotSize: Math.round(9 * surface.uiScale)
                                width: dotSize
                                height: dotSize
                                radius: dotSize / 2
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * lockTooltip.levelFrac - width / 2)))
                                color: lockTooltip.levelMuted ? Theme.fgMuted : Theme.accentSubtle
                            }
                        }
                    }

                    Text {
                        visible: lockTooltip.tipDetail.length > 0
                        width: parent.width
                        elide: Text.ElideRight
                        text: lockTooltip.tipDetail
                        font.family: Theme.fontUi
                        font.pixelSize: Math.round(13 * surface.uiScale)
                        color: Theme.fgMuted
                    }
                }
            }

            // ============================================================
            // Center-Left: Large Clock, Date & Weather (Penpot Ambient / Clock and weather)
            // ============================================================
            Column {
                id: clockBlock
                anchors.left: parent.left
                anchors.leftMargin: Math.round(79 * surface.uiScale)
                anchors.top: parent.top
                anchors.topMargin: Math.round(240 * surface.uiScale)
                spacing: Math.round(10 * surface.uiScale)
                transformOrigin: Item.Left
                scale: surface.isPasswordMode ? 0.96 : 1.0
                opacity: surface.isPasswordMode ? 0.86 : 1.0
                Behavior on scale {
                    NumberAnimation {
                        duration: 320
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on opacity {
                    NumberAnimation {
                        duration: 300
                        easing.type: Easing.OutCubic
                    }
                }

                Text {
                    text: surface.timeStr
                    font.family: Theme.fontUi
                    font.pixelSize: Math.round(208 * surface.uiScale)
                    font.weight: Font.Medium
                    font.letterSpacing: -4 * surface.uiScale
                    lineHeight: 0.92
                    color: Theme.fg
                }

                Row {
                    leftPadding: Math.round(14 * surface.uiScale)
                    spacing: Math.round(20 * surface.uiScale)

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: surface.dateStr
                        font.family: Theme.fontUi
                        font.pixelSize: Math.round(28 * surface.uiScale)
                        font.weight: Font.Medium
                        color: Theme.fg
                    }

                    Rectangle {
                        visible: surface.controller.weatherAvailable
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2
                        height: Math.round(26 * surface.uiScale)
                        color: Theme.withAlpha(Theme.fg, 0.40)
                    }

                    Row {
                        visible: surface.controller.weatherAvailable
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Math.round(10 * surface.uiScale)

                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: surface.weatherIconName
                            size: Math.round(28 * surface.uiScale)
                            color: Theme.fg
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: surface.controller.weatherTempText
                            font.family: Theme.fontUi
                            font.pixelSize: Math.round(28 * surface.uiScale)
                            font.weight: Font.Medium
                            color: Theme.fg
                        }
                    }
                }
            }

            // ============================================================
            // Bottom-Left: Compact Media Player Card (CC-aligned: 40-band CAVA rooted at progress bar bottom)
            // (Hidden completely in Quiet state when no player is active)
            // ============================================================
            Rectangle {
                id: mediaCard
                visible: !!surface.controller.player
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.leftMargin: Math.round(80 * surface.uiScale)
                anchors.bottomMargin: surface.padBottom
                width: Math.round(416 * surface.uiScale)
                height: Math.round(136 * surface.uiScale)
                radius: Math.round(22 * surface.uiScale)
                color: Theme.withAlpha(Theme.bgPanel, 0.68)
                border.width: 1
                border.color: Theme.withAlpha(Theme.accentSubtle, 0.22)
                clip: true

                readonly property real mediaFrac: surface.controller.mediaLength > 0 ? Math.max(0.0, Math.min(1.0, surface.controller.mediaPosition / surface.controller.mediaLength)) : 0.0

                MouseArea {
                    anchors.fill: parent
                    // Consume clicks so tapping card background doesn't toggle ambient/password unexpectedly
                    onClicked: {
                        if (surface.isPasswordMode)
                            passwordInput.forceActiveFocus();
                    }
                }

                // Background layer: CAVA / 40 bands aligned flush with the bottom of the progress bar (Penpot 11 gradient)
                Item {
                    id: cavaArea
                    readonly property bool spectrumActive: surface.controller.mediaPlaying && !surface.controller.muted
                    anchors.left: progTrack.left
                    anchors.right: progTrack.right
                    anchors.bottom: progTrack.bottom
                    height: Math.round(92 * surface.uiScale)
                    opacity: spectrumActive ? 0.54 : 0.22
                    Behavior on opacity {
                        NumberAnimation {
                            duration: 160
                        }
                    }

                    Row {
                        anchors.fill: parent
                        spacing: Math.max(2, Math.round(3.5 * surface.uiScale))

                        Repeater {
                            model: CavaService.barCount

                            delegate: Item {
                                required property int index
                                readonly property real gap: Math.max(2, Math.round(3.5 * surface.uiScale))
                                width: Math.max(3, (parent.width - (CavaService.barCount - 1) * gap) / CavaService.barCount)
                                height: parent.height

                                readonly property real level: (cavaArea.spectrumActive && CavaService.bars && index < CavaService.bars.length) ? CavaService.bars[index] : 0.0
                                readonly property real flatHeight: Math.max(2, Math.round(2.5 * surface.uiScale))
                                readonly property real targetHeight: (cavaArea.spectrumActive && level > 0.02) ? Math.max(flatHeight + 2, Math.round(height * level)) : flatHeight

                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    width: parent.width
                                    height: parent.targetHeight
                                    radius: Math.min(2.5, width / 2)

                                    gradient: Gradient {
                                        GradientStop {
                                            position: 0.0
                                            color: Theme.withAlpha(Theme.blend(Theme.accentSubtle, Theme.fg, 0.28), 0.90)
                                        }
                                        GradientStop {
                                            position: 1.0
                                            color: Theme.withAlpha(Theme.accent, 0.28)
                                        }
                                    }

                                    Behavior on height {
                                        NumberAnimation {
                                            duration: 55
                                            easing.type: Easing.OutQuad
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Lower-anchored artwork + title/artist + transport controls (sits snugly above progress bar)
                Item {
                    id: mediaHeader
                    anchors.bottom: progTrack.top
                    anchors.bottomMargin: Math.round(14 * surface.uiScale)
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: Math.round(18 * surface.uiScale)
                    anchors.rightMargin: Math.round(18 * surface.uiScale)
                    height: Math.round(58 * surface.uiScale)

                    // Album artwork (56x56, rounded 13px)
                    Rectangle {
                        id: artBox
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.round(56 * surface.uiScale)
                        height: width
                        radius: Math.round(13 * surface.uiScale)
                        color: Theme.bgControl
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.accentSubtle, 0.25)
                        clip: true

                        LucideIcon {
                            visible: artImg.status !== Image.Ready
                            anchors.centerIn: parent
                            name: "music"
                            size: Math.round(22 * surface.uiScale)
                            color: Theme.accentSubtle
                        }

                        Image {
                            id: artImg
                            anchors.fill: parent
                            source: (surface.controller.player && surface.controller.player.trackArtUrl) ? surface.controller.player.trackArtUrl : ""
                            fillMode: Image.PreserveAspectCrop
                            smooth: true
                            asynchronous: true
                            visible: false
                        }

                        Rectangle {
                            id: artMask
                            anchors.fill: parent
                            radius: artBox.radius
                            visible: false
                            layer.enabled: true
                        }

                        MultiEffect {
                            anchors.fill: parent
                            source: artImg
                            maskEnabled: true
                            maskSource: artMask
                            visible: artImg.status === Image.Ready
                        }
                    }

                    // Title & artist
                    Column {
                        anchors.left: artBox.right
                        anchors.leftMargin: Math.round(14 * surface.uiScale)
                        anchors.right: transportRow.left
                        anchors.rightMargin: Math.round(12 * surface.uiScale)
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Math.round(2 * surface.uiScale)

                        MarqueeText {
                            width: parent.width
                            text: (surface.controller.player && surface.controller.player.trackTitle) ? surface.controller.player.trackTitle : "Unknown Track"
                            font.family: Theme.fontJp
                            font.pixelSize: Math.round(17 * surface.uiScale)
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }

                        MarqueeText {
                            width: parent.width
                            text: (surface.controller.player && surface.controller.player.trackArtist) ? surface.controller.player.trackArtist : (surface.controller.player ? surface.controller.player.identity : "")
                            font.family: Theme.fontUi
                            font.pixelSize: Math.round(13 * surface.uiScale)
                            font.weight: Font.Normal
                            color: Theme.fgMuted
                        }
                    }

                    // Transport buttons (Previous / Play-Pause / Next)
                    Row {
                        id: transportRow
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Math.round(10 * surface.uiScale)

                        // Previous
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.round(32 * surface.uiScale)
                            height: width
                            radius: width / 2
                            color: prevMa.containsMouse ? Theme.withAlpha(Theme.fg, 0.12) : "transparent"

                            LucideIcon {
                                anchors.centerIn: parent
                                name: "skip-back"
                                size: Math.round(17 * surface.uiScale)
                                color: Theme.fg
                            }

                            MouseArea {
                                id: prevMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (surface.controller.player && surface.controller.player.canGoPrevious)
                                        surface.controller.player.previous();
                                    if (surface.isPasswordMode)
                                        passwordInput.forceActiveFocus();
                                }
                            }
                        }

                        // Play / Pause circle (44x44, Matugen Theme.accent)
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.round(44 * surface.uiScale)
                            height: width
                            radius: width / 2
                            color: playMa.pressed ? Theme.withAlpha(Theme.accent, 0.82) : (playMa.containsMouse ? Theme.blend(Theme.accent, Theme.fg, 0.10) : Theme.accent)

                            Behavior on color {
                                ColorAnimation {
                                    duration: 100
                                }
                            }

                            LucideIcon {
                                anchors.centerIn: parent
                                anchors.horizontalCenterOffset: surface.controller.mediaPlaying ? 0 : 1
                                name: surface.controller.mediaPlaying ? "pause" : "play"
                                size: Math.round(19 * surface.uiScale)
                                color: Theme.fgOnAccent
                            }

                            MouseArea {
                                id: playMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (surface.controller.player && surface.controller.player.canTogglePlaying)
                                        surface.controller.player.togglePlaying();
                                    if (surface.isPasswordMode)
                                        passwordInput.forceActiveFocus();
                                }
                            }
                        }

                        // Next
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.round(32 * surface.uiScale)
                            height: width
                            radius: width / 2
                            color: nextMa.containsMouse ? Theme.withAlpha(Theme.fg, 0.12) : "transparent"

                            LucideIcon {
                                anchors.centerIn: parent
                                name: "skip-forward"
                                size: Math.round(17 * surface.uiScale)
                                color: Theme.fg
                            }

                            MouseArea {
                                id: nextMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (surface.controller.player && surface.controller.player.canGoNext)
                                        surface.controller.player.next();
                                    if (surface.isPasswordMode)
                                        passwordInput.forceActiveFocus();
                                }
                            }
                        }
                    }
                }

                // Display-only full-width playback progress bar (bottom aligns with CAVA bars)
                Rectangle {
                    id: progTrack
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: timeRow.top
                    anchors.leftMargin: Math.round(18 * surface.uiScale)
                    anchors.rightMargin: Math.round(18 * surface.uiScale)
                    anchors.bottomMargin: Math.round(5 * surface.uiScale)
                    height: Math.max(3, Math.round(3.5 * surface.uiScale))
                    radius: height / 2
                    color: Theme.withAlpha(Theme.fgMuted, 0.28)

                    Rectangle {
                        width: Math.round(parent.width * mediaCard.mediaFrac)
                        height: parent.height
                        radius: parent.radius
                        color: Theme.accent
                        Behavior on width {
                            NumberAnimation {
                                duration: 250
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    Rectangle {
                        readonly property real dotSize: Math.round(8 * surface.uiScale)
                        width: dotSize
                        height: dotSize
                        radius: dotSize / 2
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * mediaCard.mediaFrac - width / 2)))
                        color: Theme.fg
                        Behavior on x {
                            NumberAnimation {
                                duration: 250
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                // Elapsed / Duration labels underneath the progress bar (matching CC MediaCard)
                Item {
                    id: timeRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: Math.round(18 * surface.uiScale)
                    anchors.rightMargin: Math.round(18 * surface.uiScale)
                    anchors.bottomMargin: Math.round(10 * surface.uiScale)
                    height: Math.round(15 * surface.uiScale)

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: surface.fmtSec(surface.controller.mediaPosition)
                        font.family: Theme.fontUi
                        font.pixelSize: Math.round(12 * surface.uiScale)
                        font.weight: Font.Medium
                        color: Theme.fgMuted
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: surface.controller.mediaLength > 0 ? surface.fmtSec(surface.controller.mediaLength) : "--:--"
                        font.family: Theme.fontUi
                        font.pixelSize: Math.round(12 * surface.uiScale)
                        font.weight: Font.Medium
                        color: Theme.fgMuted
                    }
                }
            }

            // ============================================================
            // Bottom-Left (Quiet state, no active media player): Signature / Quote
            // (Configurable via config.json `lock.quoteIcon`, `lock.quoteTitle`, `lock.quoteSubtitle`)
            // ============================================================
            Row {
                id: quoteSignature
                readonly property bool hasContent: Config.lockQuoteTitle.length > 0 || Config.lockQuoteSubtitle.length > 0
                readonly property bool shown: !surface.controller.player && hasContent
                visible: opacity > 0.01
                opacity: shown ? 1.0 : 0.0
                Behavior on opacity {
                    NumberAnimation {
                        duration: 220
                        easing.type: Easing.OutCubic
                    }
                }

                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.leftMargin: Math.round(80 * surface.uiScale)
                anchors.bottomMargin: surface.padBottom + Math.round(16 * surface.uiScale)
                spacing: Math.round(16 * surface.uiScale)

                Text {
                    visible: Config.lockQuoteIcon.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: Config.lockQuoteIcon
                    font.family: Theme.fontMono
                    font.pixelSize: Math.round(32 * surface.uiScale)
                    color: Theme.withAlpha(Theme.blend(Theme.fg, Theme.accentSubtle, 0.35), 0.92)
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Math.round(4 * surface.uiScale)

                    Text {
                        visible: Config.lockQuoteTitle.length > 0
                        text: Config.lockQuoteTitle
                        font.family: Theme.fontJp
                        font.pixelSize: Math.round(18 * surface.uiScale)
                        font.weight: Font.DemiBold
                        color: Theme.withAlpha(Theme.fg, 0.96)
                    }

                    Text {
                        visible: Config.lockQuoteSubtitle.length > 0
                        text: Config.lockQuoteSubtitle
                        font.family: Theme.fontJp
                        font.pixelSize: Math.round(12 * surface.uiScale)
                        font.weight: Font.Normal
                        font.letterSpacing: 0.4 * surface.uiScale
                        color: Theme.withAlpha(Theme.fgMuted, 0.65)
                    }
                }
            }

            // ============================================================
            // Bottom-Right (Ambient mode): Unlock Pill + "Press any key to continue"
            // ============================================================
            Column {
                id: unlockPrompt
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.rightMargin: Math.round(80 * surface.uiScale)
                anchors.bottomMargin: surface.padBottom + Math.round(10 * surface.uiScale)
                spacing: Math.round(14 * surface.uiScale)

                visible: surface.unlockPromptProg > 0.01
                opacity: surface.unlockPromptProg
                scale: 0.92 + 0.08 * surface.unlockPromptProg
                transform: Translate {
                    y: (1.0 - surface.unlockPromptProg) * Math.round(-28 * surface.uiScale)
                }

                Rectangle {
                    id: unlockPill
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.round(224 * surface.uiScale)
                    height: Math.round(66 * surface.uiScale)
                    radius: height / 2
                    scale: unlockMa.pressed ? 0.96 : 1.0
                    Behavior on scale {
                        NumberAnimation {
                            duration: 90
                            easing.type: Easing.OutCubic
                        }
                    }
                    color: unlockMa.containsMouse ? Theme.withAlpha(Theme.bgCard, 0.84) : Theme.withAlpha(Theme.bgPanel, 0.68)
                    border.width: 1
                    border.color: unlockMa.containsMouse ? Theme.withAlpha(Theme.accentSubtle, 0.55) : Theme.withAlpha(Theme.accentSubtle, 0.24)

                    Behavior on color {
                        ColorAnimation {
                            duration: 140
                        }
                    }
                    Behavior on border.color {
                        ColorAnimation {
                            duration: 140
                        }
                    }

                    // Circular mini avatar (48x48)
                    Rectangle {
                        id: miniAvBox
                        anchors.left: parent.left
                        anchors.leftMargin: Math.round(9 * surface.uiScale)
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.round(48 * surface.uiScale)
                        height: width
                        radius: width / 2
                        color: Theme.bgControl
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.fg, 0.55)

                        LucideIcon {
                            visible: miniAvImg.status !== Image.Ready
                            anchors.centerIn: parent
                            name: "user"
                            size: Math.round(20 * surface.uiScale)
                            color: Theme.fg
                        }

                        Image {
                            id: miniAvImg
                            anchors.fill: parent
                            anchors.margins: 1
                            source: surface.controller.avatarSource
                            fillMode: Image.PreserveAspectCrop
                            smooth: true
                            asynchronous: true
                            visible: false
                        }

                        Rectangle {
                            id: miniAvMask
                            anchors.fill: miniAvImg
                            radius: width / 2
                            visible: false
                            layer.enabled: true
                        }

                        MultiEffect {
                            anchors.fill: miniAvImg
                            source: miniAvImg
                            maskEnabled: true
                            maskSource: miniAvMask
                            visible: miniAvImg.status === Image.Ready
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: miniAvBox.right
                        anchors.leftMargin: Math.round(16 * surface.uiScale)
                        text: "Unlock"
                        font.family: Theme.fontUi
                        font.pixelSize: Math.round(20 * surface.uiScale)
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    LucideIcon {
                        anchors.right: parent.right
                        anchors.rightMargin: Math.round(22 * surface.uiScale)
                        anchors.verticalCenter: parent.verticalCenter
                        name: "arrow-right"
                        size: Math.round(20 * surface.uiScale)
                        color: Theme.fg
                    }

                    MouseArea {
                        id: unlockMa
                        anchors.fill: parent
                        enabled: !surface.isPasswordMode && !surface.controller.authenticating && !surface.controller.unlocking
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            surface.controller.pointerMovedScreen = surface.surfaceScreenName;
                            surface.controller.openPasswordMode("", surface.surfaceScreenName);
                        }
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Press any key to continue"
                    font.family: Theme.fontUi
                    font.pixelSize: Math.round(15 * surface.uiScale)
                    font.weight: Font.Medium
                    color: Theme.withAlpha(Theme.fg, 0.88)
                }
            }

            // ============================================================
            // Center-Right (Password / Typing / Verifying / Retry mode)
            // ============================================================
            Column {
                id: authBlock
                anchors.right: parent.right
                anchors.rightMargin: Math.round(145 * surface.uiScale)
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: Math.round(12 * surface.uiScale)
                width: Math.round(398 * surface.uiScale)
                spacing: Math.round(20 * surface.uiScale)

                visible: surface.authAvatarProg > 0.01 || surface.authFieldProg > 0.01 || surface.authMetaProg > 0.01

                // Avatar (114px) + Focus ring (126px) + Status/Typing/Verifying Progress Arc
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.round(128 * surface.uiScale)
                    height: width
                    opacity: surface.authAvatarProg
                    scale: (0.82 + 0.18 * surface.authAvatarProg) * surface.avatarBounceScale
                    transform: Translate {
                        y: (1.0 - surface.authAvatarProg) * Math.round(32 * surface.uiScale)
                    }

                    // Subtle outer focus ring
                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.round(126 * surface.uiScale)
                        height: width
                        radius: width / 2
                        color: "transparent"
                        border.width: 1.6
                        border.color: Theme.withAlpha(Theme.fg, 0.35)
                    }

                    // Dynamic status arc (rotates & grows per keystroke, spins while verifying, closes full circle on unlock)
                    Canvas {
                        id: arcCanvas
                        anchors.fill: parent
                        property color arcColor: surface.isRetryState ? Theme.danger : Theme.accent
                        property real spinAngle: 0
                        property real sweepRad: {
                            if (surface.controller.unlocking)
                                return Math.PI * 2;
                            if (surface.controller.authenticating)
                                return Math.PI * 0.75;
                            return (Math.PI * 0.5) + Math.min(surface.controller.password.length, 16) * (Math.PI * 0.85 / 16.0);
                        }
                        rotation: surface.typingArcAngle + spinAngle
                        Behavior on sweepRad {
                            NumberAnimation {
                                duration: 200
                                easing.type: Easing.OutCubic
                            }
                        }
                        onArcColorChanged: requestPaint()
                        onSweepRadChanged: requestPaint()
                        onWidthChanged: requestPaint()
                        Component.onCompleted: requestPaint()

                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);
                            ctx.beginPath();
                            const cx = width / 2;
                            const cy = height / 2;
                            const r = (Math.round(126 * surface.uiScale) / 2) - 1;
                            ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + sweepRad, false);
                            ctx.strokeStyle = arcColor;
                            ctx.lineWidth = Math.max(2.5, 3.4 * surface.uiScale);
                            ctx.lineCap = "round";
                            ctx.stroke();
                        }

                        NumberAnimation on spinAngle {
                            from: 0
                            to: 360
                            duration: 950
                            loops: Animation.Infinite
                            running: surface.isPasswordMode && surface.controller.authenticating
                            onRunningChanged: {
                                if (!running)
                                    arcCanvas.spinAngle = 0;
                            }
                        }
                    }

                    // Circular user avatar (114x114)
                    Rectangle {
                        id: mainAvBox
                        anchors.centerIn: parent
                        width: Math.round(114 * surface.uiScale)
                        height: width
                        radius: width / 2
                        color: Theme.bgControl

                        LucideIcon {
                            visible: mainAvImg.status !== Image.Ready
                            anchors.centerIn: parent
                            name: "user"
                            size: Math.round(42 * surface.uiScale)
                            color: Theme.fg
                        }

                        Image {
                            id: mainAvImg
                            anchors.fill: parent
                            source: surface.controller.avatarSource
                            fillMode: Image.PreserveAspectCrop
                            smooth: true
                            asynchronous: true
                            visible: false
                        }

                        Rectangle {
                            id: mainAvMask
                            anchors.fill: mainAvImg
                            radius: width / 2
                            visible: false
                            layer.enabled: true
                        }

                        MultiEffect {
                            anchors.fill: mainAvImg
                            source: mainAvImg
                            maskEnabled: true
                            maskSource: mainAvMask
                            visible: mainAvImg.status === Image.Ready
                        }
                    }
                }

                // Username (@handle)
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: surface.controller.userHandle
                    font.family: Theme.fontUi
                    font.pixelSize: Math.round(32 * surface.uiScale)
                    font.weight: Font.DemiBold
                    color: Theme.fg
                    opacity: surface.authUserProg
                    transform: Translate {
                        y: (1.0 - surface.authUserProg) * Math.round(22 * surface.uiScale)
                    }
                }

                // Password input pill (398x66, rounded 33, shakes on auth failure)
                Item {
                    width: parent.width
                    height: Math.round(66 * surface.uiScale)
                    opacity: surface.authFieldProg
                    scale: 0.90 + 0.10 * surface.authFieldProg
                    transform: Translate {
                        y: (1.0 - surface.authFieldProg) * Math.round(28 * surface.uiScale)
                    }

                    Rectangle {
                        id: passwordPill
                        anchors.fill: parent
                        radius: height / 2
                        color: Theme.withAlpha(Theme.bgPanel, 0.78)
                        border.width: 1.65
                        border.color: surface.isRetryState ? Theme.withAlpha(Theme.danger, 0.90) : Theme.withAlpha(Theme.accent, 0.88)

                        transform: Translate {
                            x: surface.shakeOffset
                        }

                        Behavior on border.color {
                            ColorAnimation {
                                duration: 160
                            }
                        }

                        LucideIcon {
                            id: pwLockIcon
                            anchors.left: parent.left
                            anchors.leftMargin: Math.round(24 * surface.uiScale)
                            anchors.verticalCenter: parent.verticalCenter
                            name: "lock"
                            size: Math.round(18 * surface.uiScale)
                            color: Theme.fgMuted
                            scale: surface.lockIconBounceScale
                            rotation: surface.lockIconTilt
                        }

                        Item {
                            anchors.left: pwLockIcon.right
                            anchors.leftMargin: Math.round(14 * surface.uiScale)
                            anchors.right: submitBtn.left
                            anchors.rightMargin: Math.round(12 * surface.uiScale)
                            anchors.verticalCenter: parent.verticalCenter
                            height: Math.round(40 * surface.uiScale)

                            Text {
                                visible: passwordInput.text.length === 0
                                anchors.verticalCenter: parent.verticalCenter
                                text: surface.controller.authenticating ? "Verifying…" : "Password"
                                font.family: Theme.fontUi
                                font.pixelSize: Math.round(18 * surface.uiScale)
                                color: Theme.fgMuted
                            }

                            TextInput {
                                id: passwordInput
                                anchors.fill: parent
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: TextInput.Password
                                passwordCharacter: "•"
                                passwordMaskDelay: 0
                                enabled: surface.isPasswordMode && !surface.controller.authenticating
                                font.family: Theme.fontUi
                                font.pixelSize: Math.round(18 * surface.uiScale)
                                color: Theme.fg
                                selectionColor: Theme.accent
                                selectedTextColor: Theme.fgOnAccent
                                clip: true
                                onTextEdited: surface.controller.updatePassword(text)
                                Keys.onReturnPressed: surface.controller.submitPassword()
                                Keys.onEnterPressed: surface.controller.submitPassword()
                                Keys.onEscapePressed: surface.controller.returnToAmbient()
                            }
                        }

                        // Circular submit button (48x48, Theme.accent)
                        Rectangle {
                            id: submitBtn
                            anchors.right: parent.right
                            anchors.rightMargin: Math.round(9 * surface.uiScale)
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.round(48 * surface.uiScale)
                            height: width
                            radius: width / 2
                            color: submitMa.pressed ? Theme.withAlpha(Theme.accent, 0.80) : (submitMa.containsMouse ? Theme.blend(Theme.accent, Theme.fg, 0.10) : Theme.accent)

                            Behavior on color {
                                ColorAnimation {
                                    duration: 100
                                }
                            }

                            LucideIcon {
                                visible: !surface.controller.authenticating
                                anchors.centerIn: parent
                                name: "arrow-right"
                                size: Math.round(20 * surface.uiScale)
                                color: Theme.fgOnAccent
                            }

                            LucideIcon {
                                id: verifySpinner
                                visible: surface.controller.authenticating
                                anchors.centerIn: parent
                                name: "loader"
                                size: Math.round(20 * surface.uiScale)
                                color: Theme.fgOnAccent

                                NumberAnimation on rotation {
                                    from: 0
                                    to: 360
                                    duration: 850
                                    loops: Animation.Infinite
                                    running: surface.isPasswordMode && verifySpinner.visible
                                    onRunningChanged: if (!running)
                                        verifySpinner.rotation = 0
                                }
                            }

                            MouseArea {
                                id: submitMa
                                anchors.fill: parent
                                enabled: surface.isPasswordMode && !surface.controller.authenticating
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: surface.controller.submitPassword()
                            }
                        }
                    }
                }

                // Status / Keyboard layout / Caps Lock / Retry error line
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    opacity: surface.authMetaProg
                    transform: Translate {
                        y: (1.0 - surface.authMetaProg) * Math.round(18 * surface.uiScale)
                    }
                    text: {
                        if (surface.controller.authenticating)
                            return "Verifying…";
                        if (surface.controller.errorMessage.length > 0)
                            return surface.controller.errorMessage;
                        return surface.controller.keyboard.label;
                    }
                    font.family: Theme.fontUi
                    font.pixelSize: Math.round(15 * surface.uiScale)
                    font.weight: Font.Medium
                    color: {
                        if (surface.controller.authenticating)
                            return Theme.accentSubtle;
                        if (surface.controller.errorMessage.length > 0 || surface.controller.keyboard.capsLock)
                            return Theme.danger;
                        return Theme.fgMuted;
                    }
                }

                // Escape / Go back hint
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: escRow.implicitWidth
                    height: Math.round(44 * surface.uiScale)
                    opacity: surface.authMetaProg
                    transform: Translate {
                        y: (1.0 - surface.authMetaProg) * Math.round(18 * surface.uiScale)
                    }

                    Row {
                        id: escRow
                        anchors.centerIn: parent
                        spacing: Math.round(10 * surface.uiScale)

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.round(44 * surface.uiScale)
                            height: Math.round(26 * surface.uiScale)
                            radius: Math.round(7 * surface.uiScale)
                            color: escMa.containsMouse ? Theme.withAlpha(Theme.bgElevated, 0.72) : Theme.withAlpha(Theme.bgPanel, 0.42)
                            border.width: 1
                            border.color: Theme.withAlpha(Theme.fgMuted, 0.55)

                            Text {
                                anchors.centerIn: parent
                                text: "Esc"
                                font.family: Theme.fontUi
                                font.pixelSize: Math.round(13 * surface.uiScale)
                                font.weight: Font.Medium
                                color: Theme.fg
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Go back"
                            font.family: Theme.fontUi
                            font.pixelSize: Math.round(15 * surface.uiScale)
                            font.weight: Font.Medium
                            color: Theme.fg
                        }
                    }

                    MouseArea {
                        id: escMa
                        anchors.fill: parent
                        enabled: surface.isPasswordMode && !surface.controller.authenticating
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: surface.controller.returnToAmbient()
                    }
                }
            }
        }
    }
}
