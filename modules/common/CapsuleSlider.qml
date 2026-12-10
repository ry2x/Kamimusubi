import QtQuick
import "../../core"

// Penpot 04 / 21 / 43 Capsule Slider (Regular 64px / Compact 56px, r=14)
// Rules:
// - 32x32 leading icon hit region stays completely independent of the 22px thumb
// - 0% and 100% stay strictly inside the 24px capsule track
// - Muted state dims fill but preserves thumb position and numeric percentage (Penpot 43)
// - Disabled/no-device state displays "—" and disables dragging (Penpot 40 / 47)
Rectangle {
    id: root

    property string label: ""
    property string iconName: "volume-2"
    property real value: 0.5 // 0.0 .. maxValue
    property real maxValue: 1.0
    property bool muted: false
    property bool disabled: false
    property bool compact: false
    property bool showDetailPill: true
    property bool iconInteractive: true
    property string valueText: disabled ? "—" : (Math.round(value * 100) + "%")

    signal moved(real newValue)
    signal iconClicked()
    signal detailClicked()

    readonly property real normalized: disabled ? 0.0 : Math.max(0, Math.min(1, value / Math.max(0.01, maxValue)))

    height: compact ? 56 : 64
    radius: 14
    color: Theme.cardSurface
    border.width: 1
    border.color: Theme.cardBorder

    Text {
        anchors.left: parent.left
        anchors.leftMargin: 16
        anchors.top: parent.top
        anchors.topMargin: root.compact ? 4 : 6
        text: root.label
        font.family: Theme.fontUi
        font.pixelSize: 13
        font.weight: Font.DemiBold
        color: Theme.fg
    }

    Row {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: root.compact ? 4 : 8
        spacing: 8

        // Leading icon hit area (32x32, r=8)
        Rectangle {
            width: 32
            height: 32
            radius: 8
            color: (!root.disabled && root.iconInteractive && iconMa.containsMouse)
                ? Theme.hoverSurface
                : (root.iconInteractive ? Theme.bgElevated : "transparent")
            opacity: root.disabled ? 0.45 : 1.0

            LucideIcon {
                anchors.centerIn: parent
                name: root.iconName
                size: 17
                color: (root.muted || root.disabled) ? Theme.fgMuted : Theme.fg
            }

            MouseArea {
                id: iconMa
                anchors.fill: parent
                enabled: !root.disabled && root.iconInteractive
                hoverEnabled: true
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.iconClicked()
            }
        }

        // Capsule track + 32px pointer hit region
        Item {
            id: trackRegion
            width: parent.width - 32 - (root.showDetailPill ? 48 + 16 : 8)
            height: 32

            Rectangle {
                id: capsule
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 24
                radius: 12
                color: Theme.track
                opacity: root.disabled ? 0.45 : 1.0
                clip: true

                // Blue fill (or muted dim fill) smoothly bounded inside capsule
                Rectangle {
                    visible: !root.disabled
                    readonly property real travel: Math.max(0, capsule.width - 24)
                    width: Math.round(24 + travel * root.normalized)
                    height: capsule.height
                    radius: 12
                    color: root.muted ? Theme.bgControl : Theme.accent
                }

                // 22px crisp white thumb strictly within 1px..width-23px
                Rectangle {
                    visible: !root.disabled
                    readonly property real travel: Math.max(0, capsule.width - 24)
                    x: Math.round(travel * root.normalized) + 1
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22
                    height: 22
                    radius: 11
                    color: root.muted ? Theme.fgMuted : "#ffffff"
                }
            }

            MouseArea {
                anchors.fill: parent
                enabled: !root.disabled
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                function updateFromX(mx) {
                    const pad = 12;
                    const usable = Math.max(1, width - pad * 2);
                    const ratio = Math.max(0, Math.min(1, (mx - pad) / usable));
                    root.moved(ratio * root.maxValue);
                }
                onPressed: mouse => updateFromX(mouse.x)
                onPositionChanged: mouse => {
                    if (pressed)
                        updateFromX(mouse.x);
                }
                onWheel: wheel => {
                    const step = (wheel.angleDelta.y > 0 ? 0.05 : -0.05) * root.maxValue;
                    root.moved(Math.max(0, Math.min(root.maxValue, root.value + step)));
                }
            }
        }

        // Trailing value/detail pill (48x28, r=8)
        Rectangle {
            visible: root.showDetailPill
            anchors.verticalCenter: parent.verticalCenter
            width: 48
            height: 28
            radius: 8
            color: detailMa.containsMouse ? Theme.hoverSurface : Theme.bgElevated

            Text {
                anchors.centerIn: parent
                text: root.valueText
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: root.muted ? Theme.fgMuted : Theme.fgMuted
            }

            MouseArea {
                id: detailMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.detailClicked()
            }
        }
    }
}
