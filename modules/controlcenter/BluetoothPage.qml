pragma ComponentBehavior: Bound
import QtQuick
import "../../core"
import "../../services"
import "../common"

// Penpot 38 / 40 Bluetooth Subpage
Column {
    id: root

    signal back

    readonly property var adapter: ConnectivityService.adapter
    readonly property bool btEnabled: ConnectivityService.btEnabled

    readonly property var connectedDevices: {
        const raw = ConnectivityService.devices;
        return raw.filter(d => d && d.connected);
    }

    readonly property var pairedDevices: {
        const raw = ConnectivityService.devices;
        return raw.filter(d => d && d.paired && !d.connected);
    }

    readonly property var discoveredDevices: {
        if (!adapter || !adapter.discovering)
            return [];
        const raw = ConnectivityService.devices;
        return raw.filter(d => d && !d.paired && !d.connected && (d.name || d.deviceName));
    }

    spacing: 10

    DeviceScan {
        id: scan
        device: root.adapter
        scanProperty: "discovering"
        available: root.visible && root.btEnabled
    }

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
            Text {
                text: "Bluetooth"
                font.family: Theme.fontUi
                font.pixelSize: 19
                font.weight: Font.DemiBold
                color: Theme.fg
            }
            Text {
                text: ConnectivityService.btUnavailable || (root.btEnabled ? "Connected & available devices" : "Off")
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fgMuted
            }
        }
    }

    AdapterPicker {
        labels: ConnectivityService.adapters.map(a => a.adapterId + " · " + a.name)
        selectedIndex: ConnectivityService.adapters.indexOf(root.adapter)
        onSelected: index => ConnectivityService.adapterId = ConnectivityService.adapters[index].adapterId
    }

    // Enable Toggle Row
    Rectangle {
        width: parent.width
        height: 48
        radius: 12
        color: btTogMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Item {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 12

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "Enable Bluetooth"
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
                color: root.btEnabled ? Theme.accent : Theme.track

                Rectangle {
                    x: root.btEnabled ? 20 : 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    radius: 10
                    color: "#ffffff"
                    Behavior on x {
                        NumberAnimation {
                            duration: 120
                        }
                    }
                }
            }
        }

        MouseArea {
            id: btTogMa
            enabled: !ConnectivityService.btUnavailable
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (root.adapter)
                root.adapter.enabled = !root.adapter.enabled
        }
    }

    // Connected section
    Text {
        visible: root.btEnabled && root.connectedDevices.length > 0
        text: "Connected"
        font.family: Theme.fontJp
        font.pixelSize: 13
        font.weight: Font.DemiBold
        color: Theme.fgMuted
    }

    Repeater {
        model: root.btEnabled ? root.connectedDevices : []

        delegate: Rectangle {
            id: connectedDevice
            required property var modelData
            width: root.width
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
                    name: "bluetooth-connected"
                    size: 16
                    color: Theme.accentSubtle
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, parent.width - 36 - btDiscBtn.width)
                    spacing: 1

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: connectedDevice.modelData.name || connectedDevice.modelData.deviceName || connectedDevice.modelData.address
                        font.family: Theme.fontUi
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    Text {
                        text: connectedDevice.modelData.batteryAvailable ? ("Connected · Battery " + Math.round(connectedDevice.modelData.battery * 100) + "%") : "Connected"
                        font.family: Theme.fontJp
                        font.pixelSize: 11
                        color: Theme.accentSubtle
                    }
                }

                Rectangle {
                    id: btDiscBtn
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(88, Math.ceil(btDiscLbl.implicitWidth) + 22)
                    height: 30
                    radius: 8
                    color: btDiscMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
                    border.width: 1
                    border.color: Theme.cardBorder

                    Text {
                        id: btDiscLbl
                        anchors.centerIn: parent
                        text: "Disconnect"
                        font.family: Theme.fontJp
                        font.pixelSize: 12
                        color: Theme.fg
                    }

                    MouseArea {
                        id: btDiscMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: connectedDevice.modelData.disconnect()
                    }
                }
            }
        }
    }

    // Paired section
    Text {
        visible: root.btEnabled
        text: "Paired devices"
        font.family: Theme.fontJp
        font.pixelSize: 13
        font.weight: Font.DemiBold
        color: Theme.fgMuted
    }

    // Empty paired state (Penpot 40)
    Rectangle {
        visible: root.btEnabled && root.pairedDevices.length === 0 && root.connectedDevices.length === 0
        width: parent.width
        height: 60
        radius: 12
        color: Theme.cardSurface
        border.width: 1
        border.color: Theme.cardBorder

        Text {
            anchors.centerIn: parent
            text: "No paired devices"
            font.family: Theme.fontJp
            font.pixelSize: 12
            color: Theme.fgMuted
        }
    }

    Repeater {
        model: root.btEnabled ? root.pairedDevices : []

        delegate: Rectangle {
            id: pairedDevice
            required property var modelData
            width: root.width
            height: 52
            radius: 12
            color: btRowMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
            border.width: 1
            border.color: Theme.cardBorder

            Row {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: 10

                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "bluetooth"
                    size: 16
                    color: Theme.fgMuted
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, parent.width - 36 - btConnBtn.width)
                    spacing: 1

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: pairedDevice.modelData.name || pairedDevice.modelData.deviceName || pairedDevice.modelData.address
                        font.family: Theme.fontUi
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    Text {
                        text: "Not connected"
                        font.family: Theme.fontJp
                        font.pixelSize: 11
                        color: Theme.fgMuted
                    }
                }

                Rectangle {
                    id: btConnBtn
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(72, Math.ceil(btConnLbl.implicitWidth) + 22)
                    height: 30
                    radius: 8
                    color: btConnMa.containsMouse ? Theme.withAlpha(Theme.accent, 0.85) : Theme.bgElevated

                    Text {
                        id: btConnLbl
                        anchors.centerIn: parent
                        text: "Connect"
                        font.family: Theme.fontJp
                        font.pixelSize: 12
                        color: Theme.fg
                    }

                    MouseArea {
                        id: btConnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pairedDevice.modelData.connect()
                    }
                }
            }

            MouseArea {
                id: btRowMa
                anchors.fill: parent
                z: -1
                hoverEnabled: true
            }
        }
    }

    // New Devices / Discover (Penpot 38 / 40)
    Text {
        visible: root.btEnabled
        text: "Available devices"
        font.family: Theme.fontJp
        font.pixelSize: 13
        font.weight: Font.DemiBold
        color: Theme.fgMuted
    }

    Rectangle {
        visible: root.btEnabled
        width: parent.width
        height: 38
        radius: 10
        color: discBtnMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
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
                id: btScanLoader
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
                    running: btScanLoader.visible
                    onRunningChanged: if (!running)
                        btScanLoader.rotation = 0
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: scan.owner ? "Stop scan" : scan.scanning ? "Scanning…" : "Scan for devices"
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fg
            }
        }

        MouseArea {
            id: discBtnMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            enabled: !scan.scanning || !!scan.owner
            onClicked: scan.toggle()
        }
    }

    Repeater {
        model: root.btEnabled ? root.discoveredDevices : []

        delegate: Rectangle {
            id: discoveredDevice
            required property var modelData
            width: root.width
            height: 48
            radius: 12
            color: newDevMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
            border.width: 1
            border.color: Theme.cardBorder

            Row {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: 10

                LucideIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "bluetooth"
                    size: 15
                    color: Theme.fgMuted
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 98
                    elide: Text.ElideRight
                    text: discoveredDevice.modelData.name || discoveredDevice.modelData.deviceName || discoveredDevice.modelData.address
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    color: Theme.fg
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Pair"
                    font.family: Theme.fontJp
                    font.pixelSize: 11
                    color: Theme.accentSubtle
                }
            }

            MouseArea {
                id: newDevMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: discoveredDevice.modelData.pair()
            }
        }
    }

    Text {
        visible: root.btEnabled && root.discoveredDevices.length === 0
        width: parent.width
        text: "Unpaired devices appear here once discovered."
        font.family: Theme.fontJp
        font.pixelSize: 11
        color: Theme.fgMuted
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
        color: btSetMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface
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
                    text: "Advanced Bluetooth settings"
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
            id: btSetMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                ShellState.closePanels();
                Config.launchCommand(Config.appBluetoothSettings);
            }
        }
    }
}
