pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "../core"

// Penpot 07 / Notifications Service:
// - DND durations (Until turned off / For 1 hour / Until tomorrow 07:00)
// - Banner hover-pause timer (5s normal / 8s long / persistent critical; max 3 banners)
// - Unread tracking preserved until explicitly read/expanded
// - 5s Undo Clear All preserving new arrivals
// - Notification preferences & per-app banner muting
Singleton {
    id: root

    // Stored persistent entries (shown in Notification Center & counted in unreadCount):
    // { id, notif, appName, appIcon, summary, body, image, urgency, actions, timestamp, unread, popupVisible, transient }
    property var items: []
    // Ephemeral banner-only entries for freedesktop `transient` notifications (e.g. `notify-send -e`);
    // bypassed from Notification Center history & unreadCount and discarded once dismissed/expired.
    property var transientPopups: []
    property int unreadCount: 0
    property int timeTick: 0

    readonly property var activePopups: {
        const merged = [];
        for (let i = 0; i < items.length; i++) {
            if (items[i].popupVisible)
                merged.push(items[i]);
        }
        for (let i = 0; i < transientPopups.length; i++) {
            if (transientPopups[i].popupVisible)
                merged.push(transientPopups[i]);
        }
        merged.sort((a, b) => b.timestamp - a.timestamp);
        return merged.slice(0, 3);
    }
    readonly property bool hasActivePopups: activePopups.length > 0

    function findEntry(id) {
        for (let i = 0; i < items.length; i++) {
            if (items[i].id === id)
                return items[i];
        }
        for (let i = 0; i < transientPopups.length; i++) {
            if (transientPopups[i].id === id)
                return transientPopups[i];
        }
        return null;
    }

    // Internal non-reactive map for banner countdowns so ticking never recreates Repeater delegates:
    // { [id]: { remainingMs: number, hovered: boolean } }
    property var _popupTimers: ({})
    property bool _hasRunningPopups: false

    // DND duration state (Penpot PROTO / DND duration)
    property string dndMode: "off" // "off" | "manual" | "1h" | "tomorrow"
    property double dndUntilMs: 0

    readonly property string alertStatusText: {
        if (ShellState.dndEnabled && (prefShowBanners || prefPlaySounds))
            return prefAllowCriticalInDnd ? "Critical alerts only" : "Paused by DND";
        if (prefShowBanners)
            return prefPlaySounds ? "Banners and sounds on" : "Banners only";
        return prefPlaySounds ? "Sounds only" : "Banners and sounds off";
    }

    readonly property string dndStatusText: {
        if (!ShellState.dndEnabled)
            return alertStatusText;
        if (dndMode === "1h" && dndUntilMs > 0) {
            const mins = Math.max(1, Math.ceil((dndUntilMs - Date.now()) / 60000));
            return "Paused for " + mins + "m · history continues";
        }
        if (dndMode === "tomorrow")
            return "Paused until tomorrow, 07:00";
        return "Paused until turned off";
    }

    // Undo clear snapshot (Penpot GUIDE / Data states: 5s Undo)
    property var _undoSnapshot: []
    property int undoClearedCount: 0
    readonly property bool canUndoClear: undoClearedCount > 0 && _undoSnapshot.length > 0

    // Preferences (Penpot PROTO / settings, persisted via ~/.config/kamimusubi/config.json)
    readonly property bool prefShowBanners: Config.notificationsShowBanners
    readonly property bool prefPlaySounds: Config.notificationsPlaySounds
    readonly property bool prefAllowCriticalInDnd: Config.notificationsAllowCriticalInDnd
    readonly property var mutedApps: {
        const map = {};
        for (const name of Config.notificationsMutedApps)
            map[name] = true;
        return map;
    }

    function setPrefShowBanners(v) {
        Config.saveNotificationSettings({
            showBanners: !!v
        });
    }

    function setPrefPlaySounds(v) {
        Config.saveNotificationSettings({
            playSounds: !!v
        });
    }

    function setPrefAllowCriticalInDnd(v) {
        Config.saveNotificationSettings({
            allowCriticalInDnd: !!v
        });
    }

    Connections {
        target: ShellState
        function onLockedChanged() {
            if (ShellState.locked)
                root.dismissAllPopups();
        }
    }

    Component.onCompleted: _publishNotificationCount()
    onItemsChanged: _publishNotificationCount()

    property int _lastPublishedCount: -1
    property int _queuedCount: -1

    function _publishNotificationCount() {
        if (ShellState.standaloneModal)
            return;
        const n = items ? items.length : 0;
        if (n === _lastPublishedCount && !countPublishProc.running)
            return;
        _queuedCount = n;
        _flushNotificationCount();
    }

    function _flushNotificationCount() {
        if (countPublishProc.running || _queuedCount < 0)
            return;
        const n = _queuedCount;
        _queuedCount = -1;
        _lastPublishedCount = n;
        countPublishProc.command = ["bash", "-c", "path=\"$1\"; val=\"$2\"; mkdir -p \"$(dirname \"$path\")\"; tmp=\"$path.tmp.$$\"; printf '%s\\n' \"$val\" > \"$tmp\" && mv -f \"$tmp\" \"$path\"", "--", Config.notificationCountStatePath, String(n)];
        countPublishProc.running = true;
    }

    Process {
        id: countPublishProc
        running: false
        onExited: {
            if (root._queuedCount >= 0)
                root._flushNotificationCount();
        }
    }

    readonly property var knownApps: {
        const seen = {};
        const list = [];
        for (let i = 0; i < items.length; i++) {
            const name = items[i].appName || "Notification";
            if (!seen[name]) {
                seen[name] = true;
                list.push(name);
            }
        }
        for (const k in mutedApps) {
            if (mutedApps[k] && !seen[k]) {
                seen[k] = true;
                list.push(k);
            }
        }
        return list;
    }

    function isAppMuted(appName) {
        return !!(appName && mutedApps[appName]);
    }

    function toggleAppMuted(appName) {
        if (!appName)
            return;
        const next = Object.assign({}, mutedApps);
        if (next[appName])
            delete next[appName];
        else
            next[appName] = true;
        Config.saveNotificationSettings({
            mutedApps: Object.keys(next).sort()
        });
    }

    function setDndDuration(mode) {
        if (mode === "off") {
            dndMode = "off";
            dndUntilMs = 0;
            ShellState.dndEnabled = false;
            return;
        }
        dndMode = mode;
        ShellState.dndEnabled = true;
        if (mode === "1h") {
            dndUntilMs = Date.now() + 60 * 60 * 1000;
        } else if (mode === "tomorrow") {
            const d = new Date();
            d.setDate(d.getDate() + 1);
            d.setHours(7, 0, 0, 0);
            dndUntilMs = d.getTime();
        } else {
            dndUntilMs = 0;
        }
    }

    function toggleDnd() {
        if (ShellState.dndEnabled)
            setDndDuration("off");
        else
            setDndDuration("manual");
    }

    function _syncUnread() {
        let u = 0;
        for (let i = 0; i < items.length; i++) {
            if (items[i].unread)
                u++;
        }
        unreadCount = u;
        ShellState.unreadNotifications = u;
    }

    function markRead(id) {
        let changed = false;
        const next = items.map(it => {
            if (it.id === id && it.unread) {
                changed = true;
                return Object.assign({}, it, {
                    unread: false
                });
            }
            return it;
        });
        if (changed) {
            items = next;
            _syncUnread();
        }
    }

    function markAllRead() {
        const next = items.map(it => Object.assign({}, it, {
                unread: false
            }));
        items = next;
        _syncUnread();
    }

    function _recomputeRunningPopups() {
        for (const k in _popupTimers) {
            const st = _popupTimers[k];
            if (st && st.remainingMs > 0) {
                _hasRunningPopups = true;
                return;
            }
        }
        _hasRunningPopups = false;
    }

    function setPopupHovered(id, hovered) {
        const key = String(id);
        if (_popupTimers[key])
            _popupTimers[key].hovered = hovered;
    }

    function dismissPopup(id) {
        delete _popupTimers[String(id)];
        _recomputeRunningPopups();
        const tIdx = transientPopups.findIndex(it => it.id === id);
        if (tIdx >= 0) {
            const target = transientPopups[tIdx];
            if (target && target.notif) {
                try {
                    target.notif.dismiss();
                } catch (e) {}
            }
            transientPopups = transientPopups.filter(it => it.id !== id);
            return;
        }
        // Penpot contract: closing a persistent banner leaves history untouched & does not mark read
        const next = items.map(it => it.id === id ? Object.assign({}, it, {
                popupVisible: false
            }) : it);
        items = next;
    }

    function dismissAllPopups() {
        _popupTimers = ({});
        _hasRunningPopups = false;
        if (transientPopups.length > 0) {
            for (let i = 0; i < transientPopups.length; i++) {
                if (transientPopups[i].notif) {
                    try {
                        transientPopups[i].notif.dismiss();
                    } catch (e) {}
                }
            }
            transientPopups = [];
        }
        let changed = false;
        const next = items.map(it => {
            if (it.popupVisible) {
                changed = true;
                return Object.assign({}, it, {
                    popupVisible: false
                });
            }
            return it;
        });
        if (changed)
            items = next;
    }

    function removeItem(id) {
        delete _popupTimers[String(id)];
        _recomputeRunningPopups();
        const target = items.find(it => it.id === id);
        if (target && target.notif) {
            try {
                target.notif.dismiss();
            } catch (e) {}
        }
        items = items.filter(it => it.id !== id);
        _syncUnread();
    }

    function removeItems(idList) {
        if (!idList || idList.length === 0)
            return;
        const set = {};
        for (let i = 0; i < idList.length; i++) {
            set[idList[i]] = true;
            delete _popupTimers[String(idList[i])];
        }
        _recomputeRunningPopups();
        for (let i = 0; i < items.length; i++) {
            if (set[items[i].id] && items[i].notif) {
                try {
                    items[i].notif.dismiss();
                } catch (e) {}
            }
        }
        items = items.filter(it => !set[it.id]);
        _syncUnread();
    }

    function clearAll() {
        if (items.length === 0)
            return;
        _popupTimers = ({});
        _hasRunningPopups = false;
        // Snapshot for 5s Undo (Penpot GUIDE / Data states)
        _undoSnapshot = items.map(it => Object.assign({}, it, {
                popupVisible: false
            }));
        undoClearedCount = _undoSnapshot.length;
        undoTimer.restart();
        items = [];
        _syncUnread();
    }

    function _storeHistory(next) {
        const limit = Math.max(1, Config.notificationsMaxCount);
        if (next.length > limit)
            next.length = limit;
        items = next;
        _syncUnread();
    }

    function undoClear() {
        if (!canUndoClear)
            return;
        undoTimer.stop();
        // Keep any newly arrived notifications at the top, restore snapshot underneath
        const existingIds = {};
        for (let i = 0; i < items.length; i++)
            existingIds[items[i].id] = true;
        const merged = items.slice();
        for (let j = 0; j < _undoSnapshot.length; j++) {
            const entry = _undoSnapshot[j];
            if (!existingIds[entry.id]) {
                existingIds[entry.id] = true;
                merged.push(entry);
            }
        }
        _undoSnapshot = [];
        undoClearedCount = 0;
        _storeHistory(merged);
    }

    function invokeAction(itemId, actionId) {
        const target = findEntry(itemId);
        if (!target || !target.notif || !target.notif.actions)
            return;
        const acts = target.notif.actions;
        for (let i = 0; i < acts.length; i++) {
            if (acts[i].identifier === actionId) {
                acts[i].invoke();
                break;
            }
        }
        if (!target.transient)
            markRead(itemId);
        dismissPopup(itemId);
    }

    function isToday(ts) {
        const now = new Date();
        const d = new Date(ts);
        return now.getFullYear() === d.getFullYear() && now.getMonth() === d.getMonth() && now.getDate() === d.getDate();
    }

    function relativeTime(ts) {
        const _dep = timeTick; // reactive refresh every 30s
        const sec = Math.max(0, Math.floor((Date.now() - ts) / 1000));
        if (sec < 60)
            return "Just now";
        const min = Math.floor(sec / 60);
        if (min < 60)
            return min + "m ago";
        const hr = Math.floor(min / 60);
        if (hr < 24)
            return hr + "h ago";
        return Math.floor(hr / 24) + "d ago";
    }

    Timer {
        id: undoTimer
        interval: 5000
        repeat: false
        onTriggered: {
            for (let i = 0; i < root._undoSnapshot.length; i++) {
                if (root._undoSnapshot[i].notif) {
                    try {
                        root._undoSnapshot[i].notif.dismiss();
                    } catch (e) {}
                }
            }
            root._undoSnapshot = [];
            root.undoClearedCount = 0;
        }
    }

    // Banner countdown ticker: mutates only _popupTimers (never touches items[] until expiration!)
    Timer {
        interval: 250
        running: root._hasRunningPopups
        repeat: true
        onTriggered: {
            const expired = [];
            for (const key in root._popupTimers) {
                const st = root._popupTimers[key];
                if (!st || st.remainingMs <= 0 || st.hovered)
                    continue;
                st.remainingMs -= 250;
                if (st.remainingMs <= 0)
                    expired.push(Number(key));
            }
            if (expired.length > 0) {
                for (let i = 0; i < expired.length; i++)
                    delete root._popupTimers[String(expired[i])];
                root._recomputeRunningPopups();
                const expSet = {};
                for (let i = 0; i < expired.length; i++)
                    expSet[expired[i]] = true;

                // Transient popups are discarded cleanly once their banner expires
                let transientChanged = false;
                const keptTransient = [];
                for (let i = 0; i < root.transientPopups.length; i++) {
                    const t = root.transientPopups[i];
                    if (expSet[t.id]) {
                        transientChanged = true;
                        if (t.notif) {
                            try {
                                t.notif.dismiss();
                            } catch (e) {}
                        }
                    } else {
                        keptTransient.push(t);
                    }
                }
                if (transientChanged)
                    root.transientPopups = keptTransient;

                let itemsChanged = false;
                const nextItems = root.items.map(it => {
                    if (expSet[it.id] && it.popupVisible) {
                        itemsChanged = true;
                        return Object.assign({}, it, {
                            popupVisible: false
                        });
                    }
                    return it;
                });
                if (itemsChanged)
                    root.items = nextItems;
            }
        }
    }

    // Relative time & DND expiration ticker (every 30s)
    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: {
            root.timeTick++;
            if (ShellState.dndEnabled && root.dndUntilMs > 0 && Date.now() >= root.dndUntilMs) {
                root.setDndDuration("off");
            }
        }
    }

    // Keep playback asynchronous and avoid overlapping sounds during notification bursts.
    Process {
        id: soundPlayer
    }

    // A stalled audio backend must not silence subsequent alerts indefinitely.
    Timer {
        running: soundPlayer.running
        interval: 10000
        onTriggered: soundPlayer.running = false
    }

    function playNotificationSound(notif) {
        if (!prefPlaySounds || notif.lastGeneration || soundPlayer.running)
            return;
        const hints = notif.hints;
        if (!hints || hints["suppress-sound"])
            return;

        const file = hints["sound-file"];
        const name = hints["sound-name"];
        let source;
        if (typeof file === "string" && file.startsWith("/"))
            source = "--file=" + file;
        else if (typeof name === "string" && /^[a-zA-Z0-9][a-zA-Z0-9_.-]*$/.test(name))
            source = "--id=" + name;
        else
            return;

        // Pass sender data as one argument, never through a shell.
        soundPlayer.exec(["canberra-gtk-play", source]);
    }

    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        actionsSupported: true
        imageSupported: true
        extraHints: ["sound"]

        onNotification: notif => {
            const isTransient = !!notif.transient;
            const appName = notif.appName || "Notification";
            const isCritical = notif.urgency === NotificationUrgency.Critical;
            const dndAllows = !ShellState.dndEnabled || (isCritical && root.prefAllowCriticalInDnd);
            const alertsAllowed = dndAllows && !root.isAppMuted(appName);
            const showBanner = alertsAllowed && !ShellState.locked && root.prefShowBanners && !ShellState.isPanelOpen("notifications");
            if (alertsAllowed)
                root.playNotificationSound(notif);

            // Freedesktop spec: transient notifications bypass server persistence; if banner is suppressed, drop immediately.
            if (isTransient && !showBanner) {
                notif.tracked = false;
                try {
                    notif.dismiss();
                } catch (e) {}
                return;
            }

            notif.tracked = true;
            const actionsCopy = [];
            if (notif.actions) {
                for (let i = 0; i < notif.actions.length; i++) {
                    actionsCopy.push({
                        identifier: notif.actions[i].identifier,
                        text: notif.actions[i].text
                    });
                }
            }

            // Penpot GUIDE / Interaction & timing: 5s normal, 8s long text, persistent critical (-1)
            const bodyStr = notif.body || "";
            const defaultMs = bodyStr.length > 90 ? 8000 : 5000;
            const timeoutMs = isCritical ? -1 : ((notif.expireTimeout > 0 && notif.expireTimeout <= 15000) ? notif.expireTimeout : defaultMs);

            // Normalize file-path icon vs image cleanly (fixes qrc:/home/... IconImage error)
            let iconStr = notif.appIcon || "";
            let imgStr = notif.image || "";
            if (!imgStr && (iconStr.startsWith("/") || iconStr.startsWith("file://"))) {
                imgStr = iconStr;
                iconStr = "";
            }
            if (imgStr.startsWith("/"))
                imgStr = "file://" + imgStr;

            const entry = {
                id: notif.id,
                notif: notif,
                appName: appName,
                appIcon: iconStr,
                summary: notif.summary || "",
                body: bodyStr,
                image: imgStr,
                urgency: notif.urgency,
                actions: actionsCopy,
                timestamp: Date.now(),
                unread: !isTransient,
                popupVisible: showBanner,
                transient: isTransient
            };

            if (showBanner && timeoutMs > 0) {
                root._popupTimers[String(notif.id)] = {
                    remainingMs: timeoutMs,
                    hovered: false
                };
                root._recomputeRunningPopups();
            } else {
                delete root._popupTimers[String(notif.id)];
                root._recomputeRunningPopups();
            }

            if (isTransient) {
                // Ensure no stale persistent entry shares this replaced ID
                if (root.items.some(it => it.id === notif.id)) {
                    root.items = root.items.filter(it => it.id !== notif.id);
                    root._syncUnread();
                }
                const nextT = root.transientPopups.filter(it => it.id !== notif.id);
                nextT.unshift(entry);
                if (nextT.length > 10) {
                    const dropped = nextT.splice(10);
                    for (let i = 0; i < dropped.length; i++) {
                        delete root._popupTimers[String(dropped[i].id)];
                        if (dropped[i].notif) {
                            try {
                                dropped[i].notif.dismiss();
                            } catch (e) {}
                        }
                    }
                    root._recomputeRunningPopups();
                }
                root.transientPopups = nextT;
                return;
            }

            // Same ID replacement (Penpot Data states: replaces_id does not inflate count)
            if (root.transientPopups.some(it => it.id === notif.id))
                root.transientPopups = root.transientPopups.filter(it => it.id !== notif.id);
            const existingIdx = root.items.findIndex(it => it.id === notif.id);
            const next = root.items.slice();
            if (existingIdx >= 0) {
                next.splice(existingIdx, 1);
            }
            next.unshift(entry);
            root._storeHistory(next);
        }
    }
}
