pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Services.Pipewire
import "../../core"
import "../common"

// Penpot 04-47 / Sound Output & Input Searchable Scrollable Popup (388x356, r=12)
Rectangle {
    id: root

    property string mode: "output" // "output" | "input"
    property string query: ""

    signal dismissed

    readonly property bool isInput: mode === "input"
    readonly property var currentDev: isInput ? Pipewire.defaultAudioSource : Pipewire.defaultAudioSink

    function devLabel(n) {
        return n ? (n.nickname || n.description || n.name || "Unknown") : "";
    }

    function devBus(n) {
        const raw = ((n && n.name) || "").toLowerCase();
        const desc = ((n && n.description) || "").toLowerCase();
        if (raw.indexOf("bluez") >= 0 || desc.indexOf("bluetooth") >= 0)
            return isInput ? "Bluetooth · Headset" : "Bluetooth · Headphones";
        if (raw.indexOf("usb") >= 0 || desc.indexOf("usb") >= 0)
            return isInput ? "USB · Microphone" : "USB · Audio";
        if (raw.indexOf("hdmi") >= 0 || desc.indexOf("hdmi") >= 0 || desc.indexOf("displayport") >= 0)
            return "HDMI / DP · Monitor";
        if (raw.indexOf("virtual") >= 0 || raw.indexOf("null") >= 0)
            return isInput ? "Virtual input" : "Virtual output";
        return isInput ? "Built-in · Microphone" : "Built-in · Speakers";
    }

    readonly property var allDevices: {
        const list = [];
        const nodes = Pipewire.nodes.values;
        for (let i = 0; i < nodes.length; i++) {
            const n = nodes[i];
            if (!n || !n.audio || n.isStream)
                continue;
            if (isInput) {
                const name = (n.name || "").toLowerCase();
                if (!n.isSink && name.indexOf(".monitor") < 0)
                    list.push(n);
            } else if (n.isSink) {
                list.push(n);
            }
        }
        return list;
    }

    readonly property var filteredDevices: {
        const q = query.trim().toLowerCase();
        if (!q)
            return allDevices;
        return allDevices.filter(n => (devLabel(n) + " " + devBus(n)).toLowerCase().indexOf(q) >= 0);
    }

    onModeChanged: {
        query = "";
        searchInput.text = "";
    }

    width: 388
    height: Math.min(356, 124 + Math.min(232, Math.max(56, filteredDevices.length * 58)))
    radius: 12
    color: Theme.bgCard
    border.width: 1
    border.color: Theme.cardBorder
    clip: true

    // Absorb clicks inside popup
    MouseArea {
        anchors.fill: parent
        z: -1
    }

    // Header: Title + 32x32 r=10 Close button (Penpot 47)
    Item {
        id: popHeader
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 8
        anchors.leftMargin: 12
        anchors.rightMargin: 8
        height: 34

        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: root.isInput ? "Input Device" : "Output Device"
            font.family: Theme.fontJp
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: Theme.fg
        }

        Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 32
            height: 32
            radius: 10
            color: clsMa.containsMouse ? Theme.hoverSurface : Theme.pillSurface
            border.width: 1
            border.color: Theme.cardBorder

            LucideIcon {
                anchors.centerIn: parent
                name: "x"
                size: 16
                color: Theme.fg
            }

            MouseArea {
                id: clsMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.dismissed()
            }
        }
    }

    // Search Input (Penpot 47: 364x36 r=8 bgElevated + 1px border)
    Rectangle {
        id: searchBar
        anchors.top: popHeader.bottom
        anchors.topMargin: 6
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        height: 36
        radius: 8
        color: Theme.bgElevated
        border.width: searchInput.activeFocus ? 1.5 : 1
        border.color: searchInput.activeFocus ? Theme.focusRing : Theme.cardBorder

        Row {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: "search"
                size: 16
                color: Theme.fgMuted
            }

            TextInput {
                id: searchInput
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 26
                text: root.query
                onTextChanged: root.query = text
                font.family: Theme.fontJp
                font.pixelSize: 12
                color: Theme.fg
                clip: true
                Keys.onEscapePressed: root.dismissed()

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: searchInput.text.length === 0 && !searchInput.inputMethodComposing
                    text: "Search devices…"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }
            }
        }
    }

    // Scrollable Device Viewport + 3px Scroll Rail (Penpot 47)
    Item {
        id: viewportBox
        anchors.top: searchBar.bottom
        anchors.topMargin: 8
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footerCount.top
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        anchors.bottomMargin: 6

        Flickable {
            id: devFlick
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: scrollRail.left
            anchors.rightMargin: 5
            contentWidth: width
            contentHeight: devCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: devCol
                width: devFlick.width
                spacing: 2

                Text {
                    visible: root.filteredDevices.length === 0
                    width: parent.width
                    height: 48
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: root.allDevices.length === 0 ? (root.isInput ? "No input devices" : "No output devices") : "No matching devices"
                    font.family: Theme.fontJp
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }

                Repeater {
                    model: root.filteredDevices

                    delegate: Rectangle {
                        id: deviceOption
                        required property var modelData
                        readonly property bool isDefault: !!(root.currentDev && modelData && root.currentDev.id === modelData.id)

                        width: devCol.width
                        height: 56
                        radius: 8
                        color: isDefault ? Theme.activeSurface : (dRowMa.pressed ? Theme.pressedSurface : (dRowMa.containsMouse ? Theme.hoverSurface : "transparent"))

                        Behavior on color {
                            ColorAnimation {
                                duration: 100
                            }
                        }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: root.isInput ? "mic" : "volume-2"
                                size: 16
                                color: deviceOption.isDefault ? Theme.accentSubtle : Theme.fgMuted
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 52
                                spacing: 2

                                MarqueeText {
                                    width: parent.width
                                    text: root.devLabel(deviceOption.modelData)
                                    font.family: Theme.fontJp
                                    font.pixelSize: 13
                                    font.weight: deviceOption.isDefault ? Font.DemiBold : Font.Medium
                                    color: Theme.fg
                                }

                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: root.devBus(deviceOption.modelData)
                                    font.family: Theme.fontJp
                                    font.pixelSize: 11
                                    color: Theme.fgMuted
                                }
                            }

                            LucideIcon {
                                visible: deviceOption.isDefault
                                anchors.verticalCenter: parent.verticalCenter
                                name: "check"
                                size: 16
                                color: Theme.accentSubtle
                            }
                        }

                        MouseArea {
                            id: dRowMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.isInput)
                                    Pipewire.preferredDefaultAudioSource = deviceOption.modelData;
                                else
                                    Pipewire.preferredDefaultAudioSink = deviceOption.modelData;
                                root.dismissed();
                            }
                        }
                    }
                }
            }
        }

        // 3px Scroll Rail + Thumb (Penpot 47)
        Rectangle {
            id: scrollRail
            visible: devFlick.contentHeight > devFlick.height + 2
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.topMargin: 2
            anchors.bottomMargin: 2
            width: 3
            radius: 2
            color: Theme.track

            Rectangle {
                width: parent.width
                radius: 2
                color: Theme.fgMuted
                height: Math.max(24, Math.round(parent.height * Math.min(1, devFlick.height / Math.max(1, devFlick.contentHeight))))
                y: Math.round((parent.height - height) * (devFlick.contentY / Math.max(1, devFlick.contentHeight - devFlick.height)))
            }
        }
    }

    // Footer Count (Penpot 47)
    Text {
        id: footerCount
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 8
        text: root.filteredDevices.length + (root.filteredDevices.length === 1 ? " device" : " devices") + " · Scroll to select"
        font.family: Theme.fontJp
        font.pixelSize: 12
        color: Theme.fgMuted
    }
}
