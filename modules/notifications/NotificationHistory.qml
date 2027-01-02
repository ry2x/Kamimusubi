pragma ComponentBehavior: Bound
import QtQuick
import "../../core"
import "../../services"

ListView {
    id: history

    required property var entries
    signal openEntry(int id)

    clip: true
    spacing: 10
    boundsBehavior: Flickable.StopAtBounds
    currentIndex: -1
    model: ListModel {
        id: rows
    }
    removeDisplaced: Transition {
        NumberAnimation {
            property: "y"
            duration: 220
            easing.type: Easing.OutCubic
        }
    }

    // Keep notification objects and expansion state outside disposable delegates.
    property var groups: ({})
    property var expandedGroups: ({})

    function toggleGroup(key) {
        const next = Object.assign({}, expandedGroups);
        next[key] = !next[key];
        expandedGroups = next;
    }

    function updateGroups() {
        const today = [];
        const earlier = [];
        const next = {};
        for (const entry of entries) {
            const app = entry.appName || "Notification";
            const isToday = NotificationService.isToday(entry.timestamp);
            const section = isToday ? today : earlier;
            const key = (isToday ? "today:" : "earlier:") + app;
            if (!next[key]) {
                next[key] = {
                    appName: app,
                    entries: [],
                    heading: section.length ? "" : (isToday ? "TODAY" : "EARLIER")
                };
                section.push(key);
            }
            next[key].entries.push(entry);
        }

        // Updating the JS array model wholesale resets the viewport. Reconcile
        // only the keys so that a read, dismissal or arrival keeps the other rows.
        const order = today.concat(earlier);
        const followNewest = atYBeginning && rows.count > 0 && rows.get(0).groupKey !== order[0];
        for (let i = rows.count - 1; i >= 0; --i) {
            if (!next[rows.get(i).groupKey])
                rows.remove(i);
        }
        groups = next;
        for (let i = 0; i < order.length; ++i) {
            const key = order[i];
            let j = i;
            while (j < rows.count && rows.get(j).groupKey !== key)
                ++j;
            if (j === rows.count)
                rows.insert(i, {
                    groupKey: key
                });
            else if (j !== i)
                rows.move(j, i, 1);
        }
        if (followNewest && order.length)
            positionViewAtBeginning();
    }

    Component.onCompleted: Qt.callLater(updateGroups)
    onEntriesChanged: Qt.callLater(updateGroups)

    delegate: Column {
        id: row
        required property int index
        required property string groupKey
        readonly property var dataGroup: history.groups[groupKey]
        width: history.width
        spacing: history.spacing

        Text {
            text: row.dataGroup?.heading ?? ""
            visible: text.length > 0
            topPadding: row.index > 0 ? 6 : 0
            font.family: Theme.fontUi
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: Theme.fgMuted
        }

        NotificationGroup {
            width: row.width
            group: row.dataGroup
            expanded: !!history.expandedGroups[row.groupKey]
            onToggleExpand: history.toggleGroup(row.groupKey)
            onClearGroup: NotificationService.removeItems(row.dataGroup.entries.map(entry => entry.id))
            onOpenEntry: id => history.openEntry(id)
            onDismissEntry: id => NotificationService.removeItem(id)
            onInvokeEntryAction: (id, actId) => NotificationService.invokeAction(id, actId)
        }
    }
}
