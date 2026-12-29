pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Networking
import "../../core"
import "../../services"
import "../common"

// Penpot 38 / 40 Wi-Fi Subpage + Inline Password Entry
Column {
    id: root

    signal back()

    property var targetNetwork: null
    property bool passwordPrompt: false
    readonly property string passwordTargetSsid: passwordPrompt && targetNetwork ? targetNetwork.name : ""
    property alias passwordInput: pwField.text
    property bool showPassword: false
    property bool connectingPassword: false
    property string connectError: ""

    readonly property var wifiDevice: ConnectivityService.wifiDevice
    readonly property bool wifiEnabled: ConnectivityService.wifiEnabled
    onWifiDeviceChanged: resetConnection()
    onWifiEnabledChanged: if (!wifiEnabled) resetConnection()
    onVisibleChanged: if (!visible) resetConnection()

    DeviceScan {
        id: scan
        device: root.wifiDevice
        scanProperty: "scannerEnabled"
        available: root.visible && root.wifiEnabled && !root.passwordPrompt
    }

    readonly property var networkList: {
        if (!wifiDevice || !wifiDevice.networks)
            return [];
        const raw = wifiDevice.networks.values;
        const arr = [];
        for (let i = 0; i < raw.length; i++) {
            if (raw[i] && raw[i].name)
                arr.push(raw[i]);
        }
        arr.sort((a, b) => (b.connected - a.connected) || ((b.signalStrength || 0) - (a.signalStrength || 0)));
        return arr;
    }

    readonly property var connectedNet: {
        for (let i = 0; i < networkList.length; i++) {
            if (networkList[i].connected)
                return networkList[i];
        }
        return null;
    }

    readonly property var availableNets: networkList.filter(n => !n.connected)

    function supportsPsk(network) {
        return network.security === WifiSecurityType.WpaPsk
            || network.security === WifiSecurityType.Wpa2Psk
            || network.security === WifiSecurityType.Sae;
    }

    function resetConnection() {
        timeout.stop();
        showPassword = false;
        passwordInput = "";
        passwordPrompt = false;
        connectingPassword = false;
        connectError = "";
        targetNetwork = null;
    }

    function openSettings() {
        Config.launchCommand(Config.appWifiSettings);
        ShellState.closePanels();
    }

    function connectNetwork(network) {
        resetConnection();
        if (!network.known && !supportsPsk(network) && network.security !== WifiSecurityType.Open
                && network.security !== WifiSecurityType.Owe) {
            openSettings();
            return;
        }
        targetNetwork = network;
        timeout.restart();
        network.connect();
    }

    function submitPassword() {
        if (!targetNetwork || !passwordPrompt || !supportsPsk(targetNetwork) || !passwordInput.length || connectingPassword)
            return;
        connectingPassword = true;
        connectError = "";
        showPassword = false;
        timeout.restart();
        targetNetwork.connectWithPsk(passwordInput);
        passwordInput = "";
    }

    function connectionFailed(reason) {
        timeout.stop();
        if (targetNetwork && reason === ConnectionFailReason.NoSecrets && supportsPsk(targetNetwork)) {
            connectError = connectingPassword ? "Password rejected. Try again." : "";
            connectingPassword = false;
            passwordPrompt = true;
            pwField.forceActiveFocus();
            return;
        }
        resetConnection();
        connectError = reason === ConnectionFailReason.WifiNetworkLost ? "Network no longer available."
            : reason === ConnectionFailReason.WifiAuthTimeout ? "Authentication timed out."
            : reason === ConnectionFailReason.NoSecrets ? "Credentials required. Open advanced Wi-Fi settings."
            : "Connection failed. Check advanced Wi-Fi settings.";
    }

    // The backend owns the request. Stop observing it when the page closes.
    Connections {
        target: root.targetNetwork
        function onConnectionFailed(reason) { root.connectionFailed(reason); }
        function onConnectedChanged() {
            if (root.targetNetwork && root.targetNetwork.connected)
                root.resetConnection();
        }
    }
    Timer {
        id: timeout
        interval: 45000
        onTriggered: {
            root.resetConnection();
            root.connectError = "Connection timed out.";
        }
    }
    onTargetNetworkChanged: if (!targetNetwork && (passwordPrompt || timeout.running)) resetConnection()

    spacing: 10

    // Subpage Header
    Row {
        width: parent.width
        spacing: 10

        IconButton {
            iconName: "chevron-left"
            onClicked: {
                if (root.passwordTargetSsid.length > 0) {
                    root.resetConnection();
                } else {
                    root.back();
                }
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 52
            Text {
                text: root.passwordTargetSsid.length > 0 ? "Connect to Wi-Fi" : "Wi-Fi"
                font.family: Theme.fontJp
                font.pixelSize: 19
                font.weight: Font.DemiBold
                color: Theme.fg
            }
            Text {
                width: parent.width
                elide: Text.ElideRight
                text: root.passwordTargetSsid.length > 0
                    ? root.passwordTargetSsid
                    : (!root.wifiEnabled
                        ? (ConnectivityService.wifiUnavailable || "Off")
                        : (root.connectedNet ? ("Connected to " + root.connectedNet.name) : "Not connected"))
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fgMuted
            }
        }
    }

    // ==================== INLINE PASSWORD ENTRY (Penpot 38) ====================
    Column {
        visible: root.passwordTargetSsid.length > 0
        width: parent.width
        spacing: 10

        Rectangle {
            width: parent.width
            height: 52
            radius: 12
            color: Theme.cardSurface
            border.width: 1
            border.color: Theme.cardBorder

            Row {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 10

                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "wifi"
                    size: 16
                    color: Theme.accentSubtle
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    Text {
                        text: root.passwordTargetSsid
                        font.family: Theme.fontUi
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }
                    Text {
                        text: root.connectingPassword ? "Connecting…" : "Password required"
                        font.family: Theme.fontJp
                        font.pixelSize: 12
                        color: Theme.fgMuted
                    }
                }
            }
        }

        Text {
            text: "Password"
            font.family: Theme.fontJp
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: Theme.fgMuted
        }

        Rectangle {
            width: parent.width
            height: 40
            radius: 10
            color: Theme.cardSurface
            border.width: pwField.activeFocus ? 1.5 : 1
            border.color: root.connectError.length > 0
                ? Theme.criticalFg
                : (pwField.activeFocus ? Theme.focusRing : Theme.cardBorder)

            Row {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 8
                spacing: 8

                TextInput {
                    id: pwField
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 34
                    enabled: !root.connectingPassword
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                    echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                    font.family: Theme.fontUi
                    font.pixelSize: 14
                    color: Theme.fg
                    clip: true
                    Keys.onReturnPressed: root.submitPassword()
                    Keys.onEnterPressed: root.submitPassword()
                }

                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: root.showPassword ? "eye-off" : "eye"
                    size: 16
                    color: Theme.fgMuted

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.showPassword = !root.showPassword
                    }
                }
            }
        }

        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            text: root.connectError.length > 0
                ? root.connectError
                : "Enter the password to connect to this network."
            font.family: Theme.fontJp
            font.pixelSize: 12
            color: root.connectError.length > 0 ? Theme.criticalFg : Theme.fgMuted
        }

        Row {
            width: parent.width
            spacing: 8

            Rectangle {
                width: (parent.width - 8) / 2
                height: 38
                radius: 10
                color: pwCancelMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
                border.width: 1
                border.color: Theme.cardBorder

                Text {
                    anchors.centerIn: parent
                    text: "Cancel"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fg
                }

                MouseArea {
                    id: pwCancelMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.resetConnection();
                    }
                }
            }

            Rectangle {
                width: (parent.width - 8) / 2
                height: 38
                radius: 10
                color: (root.passwordInput.length > 0 && !root.connectingPassword)
                    ? (pwSubMa.containsMouse ? Theme.withAlpha(Theme.accent, 0.88) : Theme.accent)
                    : Theme.bgHover

                Text {
                    anchors.centerIn: parent
                    text: root.connectingPassword ? "Connecting…" : "Connect"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: (root.passwordInput.length > 0 && !root.connectingPassword) ? Theme.fgOnAccent : Theme.fgMuted
                }

                MouseArea {
                    id: pwSubMa
                    anchors.fill: parent
                    enabled: root.passwordInput.length > 0 && !root.connectingPassword
                    hoverEnabled: true
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.submitPassword()
                }
            }
        }
    }

    // ==================== MAIN WI-FI LIST ====================
    Column {
        visible: root.passwordTargetSsid.length === 0
        width: parent.width
        spacing: 10

        Text {
            visible: text.length > 0
            width: parent.width
            wrapMode: Text.WordWrap
            text: root.connectError || (root.targetNetwork ? "Connecting…" : "")
            font.family: Theme.fontJp
            font.pixelSize: 12
            color: root.connectError ? Theme.criticalFg : Theme.fgMuted
        }

        AdapterPicker {
            labels: ConnectivityService.wifiDevices.map(d => d.name)
            selectedIndex: ConnectivityService.wifiDevices.indexOf(root.wifiDevice)
            onSelected: index => ConnectivityService.wifiName = ConnectivityService.wifiDevices[index].name
        }

        // Wi-Fi Enable Switch Row
        Rectangle {
            width: parent.width
            height: 48
            radius: 12
            color: toggleMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
            border.width: 1
            border.color: Theme.cardBorder

            Item {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 12

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: ConnectivityService.wifiDevices.length > 1 ? "Enable Wi-Fi (all adapters)" : "Enable Wi-Fi"
                    font.family: Theme.fontJp
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    color: Theme.fg
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 42
                    height: 24
                    radius: 12
                    color: root.wifiEnabled ? Theme.accent : Theme.track

                    Rectangle {
                        x: root.wifiEnabled ? 20 : 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 20
                        height: 20
                        radius: 10
                        color: "#ffffff"
                        Behavior on x { NumberAnimation { duration: 120 } }
                    }
                }
            }

            MouseArea {
                id: toggleMa
                enabled: !ConnectivityService.wifiUnavailable
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
            }
        }

        // Penpot 40: Wi-Fi Off state
        Rectangle {
            visible: !Networking.wifiEnabled && !ConnectivityService.wifiUnavailable
            width: parent.width
            height: 88
            radius: 12
            color: Theme.cardSurface
            border.width: 1
            border.color: Theme.cardBorder

            Column {
                anchors.centerIn: parent
                spacing: 8

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Wi-Fi is off"
                    font.family: Theme.fontJp
                    font.pixelSize: 13
                    color: Theme.fgMuted
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 116
                    height: 32
                    radius: 8
                    color: enMa.containsMouse ? Theme.hoverSurface : Theme.bgElevated
                    border.width: 1
                    border.color: Theme.cardBorder

                    Text {
                        anchors.centerIn: parent
                        text: "Turn on"
                        font.family: Theme.fontJp
                        font.pixelSize: 12
                        color: Theme.fg
                    }

                    MouseArea {
                        id: enMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Networking.wifiEnabled = true
                    }
                }
            }
        }

        // Connected Network Card
        Rectangle {
            visible: root.wifiEnabled && !!root.connectedNet
            width: parent.width
            height: 54
            radius: 12
            color: Theme.activeSurface
            border.width: 1
            border.color: Theme.focusRing

            Row {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: 10

                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "wifi"
                    size: 16
                    color: Theme.accentSubtle
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, parent.width - 36 - wifiDiscBtn.width)
                    spacing: 1

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: root.connectedNet ? root.connectedNet.name : ""
                        font.family: Theme.fontUi
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    Text {
                        text: "Connected · Saved"
                        font.family: Theme.fontJp
                        font.pixelSize: 12
                        color: Theme.accentSubtle
                    }
                }

                Rectangle {
                    id: wifiDiscBtn
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(88, Math.ceil(wifiDiscLbl.implicitWidth) + 22)
                    height: 30
                    radius: 8
                    color: discMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
                    border.width: 1
                    border.color: Theme.cardBorder

                    Text {
                        id: wifiDiscLbl
                        anchors.centerIn: parent
                        text: "Disconnect"
                        font.family: Theme.fontJp
                        font.pixelSize: 12
                        color: Theme.fg
                    }

                    MouseArea {
                        id: discMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.wifiDevice) root.wifiDevice.disconnect()
                    }
                }
            }
        }

        // Available Networks Header + Scan button (matched to BluetoothPage)
        Text {
            visible: root.wifiEnabled
            text: "Available networks"
            font.family: Theme.fontJp
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: Theme.fgMuted
        }

        Rectangle {
            visible: root.wifiEnabled && !!root.wifiDevice
            width: parent.width
            height: 38
            radius: 10
            color: wifiScanMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
            border.width: 1
            border.color: Theme.cardBorder

            Row {
                anchors.centerIn: parent
                spacing: 8

                LucideIcon {
                    visible: !scan.scanning
                    anchors.verticalCenter: parent.verticalCenter
                    name: "search"
                    size: 15
                    color: Theme.fg
                }

                LucideIcon {
                    id: wifiScanLoader
                    visible: !!scan.scanning
                    anchors.verticalCenter: parent.verticalCenter
                    name: "loader"
                    size: 15
                    color: Theme.fg

                    NumberAnimation on rotation {
                        from: 0
                        to: 360
                        duration: 900
                        loops: Animation.Infinite
                        running: wifiScanLoader.visible
                        onRunningChanged: if (!running) wifiScanLoader.rotation = 0
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: scan.owner ? "Stop scan" : scan.scanning ? "Scanning…" : "Scan for networks"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fg
                }
            }

            MouseArea {
                id: wifiScanMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                enabled: !scan.scanning || !!scan.owner
                onClicked: scan.toggle()
            }
        }

        // Empty / No adapter states (Penpot 40)
        Rectangle {
            visible: root.wifiEnabled && root.availableNets.length === 0 && !root.connectedNet
            width: parent.width
            height: 76
            radius: 12
            color: Theme.cardSurface
            border.width: 1
            border.color: Theme.cardBorder

            Column {
                anchors.centerIn: parent
                spacing: 4

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.wifiDevice ? "No networks found" : "No Wi-Fi adapter detected"
                    font.family: Theme.fontJp
                    font.pixelSize: 13
                    color: Theme.fgMuted
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Try rescanning if your network is not listed."
                    font.family: Theme.fontJp
                    font.pixelSize: 11
                    color: Theme.fgMuted
                }
            }
        }

        Repeater {
            model: root.wifiEnabled ? root.availableNets : []

            delegate: Rectangle {
                id: networkItem
                required property var modelData
                readonly property bool secured: modelData.security !== WifiSecurityType.Open && modelData.security !== WifiSecurityType.Owe

                width: root.width
                height: 52
                radius: 12
                color: netMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
                border.width: 1
                border.color: Theme.cardBorder

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    spacing: 10

                    LucideIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "wifi"
                        size: 16
                        color: Theme.fgMuted
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, parent.width - 36 - wifiConnBtn.width)
                        spacing: 1

                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: networkItem.modelData.name
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }

                        Text {
                            text: {
                                const sig = Math.round((networkItem.modelData.signalStrength || 0) * 100) + "%";
                                if (networkItem.modelData.known)
                                    return "Saved · " + sig;
                                if (root.supportsPsk(networkItem.modelData))
                                    return "Password required · " + sig;
                                if (networkItem.secured)
                                    return "Advanced settings · " + sig;
                                return (networkItem.modelData.security === WifiSecurityType.Owe ? "Enhanced Open" : "Open") + " · " + sig;
                            }
                            font.family: Theme.fontJp
                            font.pixelSize: 11
                            color: Theme.fgMuted
                        }
                    }

                    Rectangle {
                        id: wifiConnBtn
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(72, Math.ceil(wifiConnLbl.implicitWidth) + 22)
                        height: 30
                        radius: 8
                        color: connMa.containsMouse ? Theme.withAlpha(Theme.accent, 0.85) : Theme.bgElevated

                        Text {
                            id: wifiConnLbl
                            anchors.centerIn: parent
                            text: networkItem.secured && !networkItem.modelData.known && !root.supportsPsk(networkItem.modelData) ? "Settings" : "Connect"
                            font.family: Theme.fontJp
                            font.pixelSize: 12
                            color: Theme.fg
                        }

                        MouseArea {
                            id: connMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            enabled: !root.targetNetwork
                            onClicked: root.connectNetwork(networkItem.modelData)
                        }
                    }
                }

                MouseArea {
                    id: netMa
                    anchors.fill: parent
                    z: -1
                    hoverEnabled: true
                }
            }
        }

        Item {
            width: parent.width
            height: 9

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 1
                color: Theme.cardBorder
            }
        }

        // Settings App Link (Penpot 38)
        Rectangle {
            width: parent.width
            height: 50
            radius: 12
            color: wifiSetMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
            border.width: 1
            border.color: Theme.cardBorder

            Row {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 28
                    spacing: 1
                    Text {
                        text: "Advanced Wi-Fi settings"
                        font.family: Theme.fontJp
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Theme.fg
                    }
                    Text {
                        text: "Open in Settings"
                        font.family: Theme.fontJp
                        font.pixelSize: 11
                        color: Theme.fgMuted
                    }
                }

                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "external-link"
                    size: 15
                    color: Theme.fgMuted
                }
            }

            MouseArea {
                id: wifiSetMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openSettings()
            }
        }
    }
}
