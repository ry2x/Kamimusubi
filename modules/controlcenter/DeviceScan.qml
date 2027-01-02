import QtQuick

// A scan already in progress may belong to another application. Only stop
// requests made by this page, on the device that received the request.
QtObject {
    id: root
    required property var device
    required property string scanProperty
    required property bool available
    property var owner: null
    readonly property bool scanning: !!(device && device[scanProperty])

    function toggle() {
        if (owner) {
            stop();
        } else if (available && device && !scanning) {
            owner = device;
            owner[scanProperty] = true;
        }
    }
    function stop() {
        if (owner) {
            const previous = owner;
            owner = null;
            previous[scanProperty] = false;
        }
    }
    onDeviceChanged: if (device !== owner)
        stop()
    onAvailableChanged: if (!available)
        stop()
    onScanningChanged: if (!scanning && device === owner)
        owner = null
    Component.onDestruction: stop()
}
