import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../../services"

// Penpot 07 / Notifications Desktop Banners (top-right, 392px wide, max 3 visible, 8px gap)
// Uses ListModel + ListView transitions so new alerts slide in from the right while older alerts slide smoothly downward.
PanelWindow {
    id: win

    readonly property var activePopups: NotificationService.items.filter(it => it.popupVisible).slice(0, 3)

    function findEntry(id) {
        const list = NotificationService.items;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === id)
                return list[i];
        }
        return null;
    }

    function syncModel() {
        const desired = win.activePopups;
        const desiredIds = {};
        for (let i = 0; i < desired.length; i++)
            desiredIds[desired[i].id] = true;

        // 1. Remove expired / evicted banners (triggers slide-out + removeDisplaced upward glide)
        for (let i = bannerModel.count - 1; i >= 0; i--) {
            const curId = bannerModel.get(i).notifId;
            if (!desiredIds[curId])
                bannerModel.remove(i);
        }

        // 2. Insert newly arrived banners at their target index (triggers right slide-in + downward displacement of older cards)
        for (let i = 0; i < desired.length; i++) {
            const id = desired[i].id;
            let existingIdx = -1;
            for (let j = 0; j < bannerModel.count; j++) {
                if (bannerModel.get(j).notifId === id) {
                    existingIdx = j;
                    break;
                }
            }
            if (existingIdx < 0) {
                bannerModel.insert(Math.min(i, bannerModel.count), { notifId: id });
            } else if (existingIdx !== i) {
                bannerModel.move(existingIdx, Math.min(i, bannerModel.count - 1), 1);
            }
        }
    }

    onActivePopupsChanged: syncModel()
    Component.onCompleted: Qt.callLater(syncModel)

    WlrLayershell.namespace: "kamimusubi-notifications"
    WlrLayershell.layer: WlrLayer.Overlay

    anchors {
        top: true
        right: true
    }

    margins {
        top: 16
        right: 16
    }

    // Fixed transparent canvas prevents Hyprland layer resize bounce during slide animations
    implicitWidth: 400
    implicitHeight: 620
    exclusiveZone: 0
    color: "transparent"

    // Only the actual visible banners capture pointer events; empty area below passes through cleanly
    mask: Region {
        item: hitRegion
    }

    Item {
        id: hitRegion
        anchors.top: parent.top
        anchors.right: parent.right
        width: 392
        height: Math.min(win.implicitHeight, Math.max(0, bannerList.contentHeight))
    }

    ListModel {
        id: bannerModel
    }

    ListView {
        id: bannerList
        anchors.top: parent.top
        anchors.right: parent.right
        width: 392
        height: parent.height
        spacing: 8
        interactive: false
        clip: false
        model: bannerModel

        // New notification slides in briskly from the right edge with fade
        add: Transition {
            ParallelAnimation {
                NumberAnimation {
                    property: "x"
                    from: 408
                    to: 0
                    duration: 280
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    property: "opacity"
                    from: 0.0
                    to: 1.0
                    duration: 200
                    easing.type: Easing.OutCubic
                }
            }
        }

        // Older notifications smoothly slide downward to make room
        addDisplaced: Transition {
            NumberAnimation {
                properties: "x,y"
                duration: 280
                easing.type: Easing.OutCubic
            }
        }

        // Dismissed / expired notification glides out to the right
        remove: Transition {
            ParallelAnimation {
                NumberAnimation {
                    property: "x"
                    to: 240
                    duration: 200
                    easing.type: Easing.InCubic
                }
                NumberAnimation {
                    property: "opacity"
                    to: 0.0
                    duration: 180
                    easing.type: Easing.InCubic
                }
            }
        }

        // Remaining banners glide smoothly upward when one above is dismissed
        removeDisplaced: Transition {
            NumberAnimation {
                properties: "x,y"
                duration: 240
                easing.type: Easing.OutCubic
            }
        }

        move: Transition {
            NumberAnimation {
                properties: "x,y"
                duration: 260
                easing.type: Easing.OutCubic
            }
        }

        moveDisplaced: Transition {
            NumberAnimation {
                properties: "x,y"
                duration: 260
                easing.type: Easing.OutCubic
            }
        }

        delegate: Item {
            id: slot
            required property int notifId

            // Keep last valid entry cached so exit animation keeps rendering smoothly even if removed from items[]
            property var cachedEntry: win.findEntry(notifId)
            readonly property var liveEntry: win.findEntry(notifId)
            onLiveEntryChanged: {
                if (liveEntry)
                    cachedEntry = liveEntry;
            }

            width: 392
            height: cardLoader.item ? cardLoader.item.implicitHeight : 1

            Loader {
                id: cardLoader
                active: !!slot.cachedEntry
                width: 392
                sourceComponent: NotificationCard {
                    width: 392
                    entry: slot.cachedEntry
                    standalone: true
                    clickable: false
                    onHoverChanged: h => NotificationService.setPopupHovered(slot.notifId, h)
                    onDismissed: NotificationService.dismissPopup(slot.notifId)
                    onActionTriggered: actId => NotificationService.invokeAction(slot.notifId, actId)
                }
            }
        }
    }
}
