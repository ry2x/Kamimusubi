pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Networking
import "../core"

Singleton {
    id: root

    // Keep the status bar and lock screen on a connected interface, even
    // while the user is configuring another adapter in Control Center.
    readonly property var wifiDevices: Networking.devices.values.filter(d => d && d.type === DeviceType.Wifi)
    readonly property var primaryWifi: wifiDevices.find(d => d.connected) || wifiDevices.find(d => d.nmManaged) || wifiDevices[0] || null
    property string wifiName: ""
    readonly property var wifiDevice: wifiDevices.find(d => d.name === wifiName) || primaryWifi

    readonly property string wifiUnavailable: {
        if (Networking.backend === NetworkBackendType.None || (!wifiDevice && !nmPresent))
            return "Service unavailable";
        if (!wifiDevice)
            return "No Wi-Fi adapter";
        if (!Networking.wifiHardwareEnabled)
            return "Hardware blocked";
        if (Networking.wifiEnabled && !wifiDevice.nmManaged)
            return "Unmanaged adapter";
        return "";
    }
    readonly property bool wifiEnabled: !wifiUnavailable && Networking.wifiEnabled

    readonly property var adapters: Bluetooth.adapters.values
    property string adapterId: ""
    readonly property var adapter: adapters.find(a => a.adapterId === adapterId) || Bluetooth.defaultAdapter || adapters[0] || null
    readonly property var devices: adapter ? adapter.devices.values : []
    readonly property string btUnavailable: {
        if (!adapter)
            return bluezPresent ? "No Bluetooth adapter" : "Service unavailable";
        if (adapter.state === BluetoothAdapterState.Blocked)
            return "Bluetooth blocked";
        return "";
    }
    readonly property bool btEnabled: !!(adapter && adapter.enabled && !btUnavailable)

    // The network backend is fixed at startup. When devices disappear,
    // distinguish a stopped service from missing hardware without starting it.
    property bool bluezPresent: false
    property bool nmPresent: Networking.backend !== NetworkBackendType.None
    Timer {
        running: (!root.adapter || !root.wifiDevice) && ShellState.isPanelOpen("control-center")
        triggeredOnStart: true
        repeat: true
        interval: 5000
        onTriggered: if (!serviceProbe.running) serviceProbe.running = true
    }
    Process {
        id: serviceProbe
        command: ["busctl", "--system", "--timeout=2s", "call", "org.freedesktop.DBus",
                  "/org/freedesktop/DBus", "org.freedesktop.DBus", "ListNames"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.bluezPresent = text.includes('"org.bluez"');
                root.nmPresent = text.includes('"org.freedesktop.NetworkManager"');
            }
        }
    }
}
