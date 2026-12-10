pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.UPower
import "../core"

// Penpot 41 / 42 / 44 Hardware Battery State Contract
Singleton {
    id: root

    readonly property var dev: UPower.displayDevice
    readonly property bool _hardwareBattery: !!(dev && dev.isLaptopBattery)
    readonly property bool hasBattery: {
        if (Config.batteryShow === false)
            return false;
        if (Config.batteryShow === true)
            return !!dev;
        return _hardwareBattery;
    }
    readonly property bool ready: !!(hasBattery && dev.ready)
    readonly property int percent: ready ? Math.max(0, Math.min(100, Math.round(dev.percentage * 100))) : -1
    readonly property string percentText: ready ? (percent + "%") : "—"

    readonly property bool isCharging: !!(ready && dev.state === UPowerDeviceState.Charging)
    readonly property bool isFullyCharged: !!(ready && (dev.state === UPowerDeviceState.FullyCharged || (dev.state === UPowerDeviceState.Charging && percent >= 100)))
    readonly property bool isPluggedPaused: !!(ready && (dev.state === UPowerDeviceState.PendingCharge || dev.state === UPowerDeviceState.PendingDischarge))
    readonly property bool isDischarging: !!(ready && dev.state === UPowerDeviceState.Discharging)
    readonly property bool acConnected: isCharging || isFullyCharged || isPluggedPaused

    readonly property bool isCritical: ready && (percent <= 5 || dev.warningLevel === UPowerDeviceWarningLevel.Critical || dev.warningLevel === UPowerDeviceWarningLevel.Action)
    readonly property bool isLow: ready && (isCritical || percent <= 15 || dev.warningLevel === UPowerDeviceWarningLevel.Low)

    // Exact Penpot 42 Lucide icon contract: lightning only while charging; warning color separate
    readonly property string iconName: {
        if (!ready)
            return "battery";
        if (isCharging && !isFullyCharged)
            return "battery-charging";
        if (isCritical)
            return "battery-warning";
        if (isFullyCharged || isPluggedPaused || percent >= 70)
            return "battery-full";
        if (percent >= 35)
            return "battery-medium";
        return "battery-low";
    }

    readonly property string stateLabel: {
        if (!ready) return "Unavailable";
        if (isFullyCharged) return "Fully charged";
        if (isCharging) return "Charging";
        if (isPluggedPaused) return "Plugged in (paused)";
        if (isDischarging) return "Discharging";
        return "Unknown";
    }

    readonly property string acLabel: acConnected ? "Connected" : "Unplugged"

    readonly property string remainingTimeText: {
        if (!ready)
            return "";
        const secs = isCharging ? (dev.timeToFull || 0) : (dev.timeToEmpty || 0);
        if (!secs || secs <= 0)
            return "";
        const hrs = Math.floor(secs / 3600);
        const mins = Math.floor((secs % 3600) / 60);
        if (hrs > 0)
            return hrs + "h " + mins + "m";
        return mins + "m";
    }

    property string lastUpdatedText: Qt.formatDateTime(new Date(), "HH:mm:ss")

    function refresh() {
        lastUpdatedText = Qt.formatDateTime(new Date(), "HH:mm:ss");
    }

    Connections {
        target: root.dev
        function onPercentageChanged() { root.refresh(); }
        function onStateChanged() { root.refresh(); }
    }
}
