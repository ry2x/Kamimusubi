import QtQuick
import Quickshell.Io

Item {
    id: root

    required property bool active
    property var keyboard: null
    readonly property bool capsLock: !!keyboard && keyboard.capsLock === true
    readonly property string label: {
        const layout = _formatKeymap(keyboard && keyboard.active_keymap);
        if (!keyboard || typeof keyboard.capsLock !== "boolean")
            return layout;
        return (layout ? layout + "   ·   " : "") + "Caps Lock " + (capsLock ? "on" : "off");
    }

    function _readKeyboard(raw) {
        try {
            const devices = JSON.parse(raw).keyboards;
            if (Array.isArray(devices))
                return devices.find(k => k && k.main === true) || devices[0] || null;
        } catch (err) {
            // hyprctl may not have a snapshot during hotplug.
        }
        return null;
    }

    function _formatKeymap(raw) {
        const s = typeof raw === "string" ? raw.trim() : "";
        if (!s)
            return "";
        const low = s.toLowerCase();
        if (low.indexOf("japanese") >= 0 || low.indexOf("japan") >= 0)
            return "JP";
        if (low.indexOf("english (us") >= 0 || low === "us")
            return "US";
        if (low.indexOf("english (uk") >= 0 || low === "gb")
            return "UK";
        const paren = s.match(/\(([^)]+)\)/);
        if (paren && paren[1].length <= 4)
            return paren[1].toUpperCase();
        return s.slice(0, 2).toUpperCase();
    }

    Process {
        id: probe
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: root.keyboard = root._readKeyboard(this.text)
        }
    }

    Timer {
        interval: 350
        running: root.active
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!probe.running)
                probe.running = true;
        }
    }
}
