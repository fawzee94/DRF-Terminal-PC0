import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "Notifications.js" as Notifications

// Nino as the notification daemon: owns the D-Bus name (no other daemon
// may run — swaync grabs it first), keeps the history and unread count,
// do-not-disturb, and opens popup cards (openCard). Plain records (see
// Notifications.js) go to views; the app's live Notification objects stay
// here, for actions and closing. A notification the app or an action
// closes is gone everywhere.
Item {
    id: root

    // The module's options from config: popups' `corner` and `margin`...
    property var options: ({})
    // Where popups open (Nino's openCard place), defaults until options come...
    readonly property var place: ({ corner: options && options.corner ? options.corner : "topRight",
        margin: options && typeof options.margin === "number" ? options.margin : 12 })
    // Newest first, at most historyCap; transient ones never enter...
    property var history: []
    // Every notification still alive, by id → its record (history + transient popups)...
    property var live: ({})
    // The open popups' ids, oldest first...
    property var shown: []
    // Do not disturb: popups held (critical still pops), still recorded...
    property bool dnd: false
    // The history card is open: no popups at all (open ones close)...
    property bool historyOpen: false
    readonly property int unread: Notifications.unreadCount(history)
    // id → the app's Notification object (kept tracked while we hold it)...
    property var objects: ({})

    readonly property int historyCap: 50
    readonly property int maxPopups: 3
    readonly property int fallbackMs: 5000

    // Nino opens one of this module's cards (a popup) at `place`...
    signal openCard(string kind, string id, var args, var place)

    NotificationServer {
        // Open notifications survive a Quickshell reload...
        keepOnReload: true
        persistenceSupported: true
        bodyMarkupSupported: true
        actionsSupported: true
        imageSupported: true
        onNotification: n => root.arrived(n)
    }

    // A new notification: keep it alive, follow its changes, take it in...
    function arrived(n) {
        // tracked = keep the object alive past this signal...
        n.tracked = true;
        if (objects[n.id] !== n) follow(n);
        take(n);
    }

    // Follow one live notification: an app replacing it (same id) updates
    // this object in place, so every change is taken in again; a close by
    // anyone makes it gone...
    function follow(n) {
        const id = n.id;
        // A change after it closed (a dying object) is ignored...
        let open = true;
        const again = () => { if (open) root.take(n); };
        for (const changed of [n.summaryChanged, n.bodyChanged, n.appIconChanged, n.imageChanged, n.actionsChanged, n.urgencyChanged])
            changed.connect(again);
        n.closed.connect(reason => { open = false; root.gone(id); });
    }

    // The notification as it is now: recorded (top of the history,
    // unread), and popped — or its open popup shows the new record and
    // starts its time again...
    function take(n) {
        const record = recordOf(n);
        objects = Object.assign({}, objects, { [record.id]: n });
        live = Object.assign({}, live, { [record.id]: record });
        const before = history;
        history = Notifications.recorded(history, record, historyCap);
        // Pushed past the cap: let those go...
        for (const old of before)
            if (!history.some(r => r.id === old.id)) release(old.id, false);
        // ponytail: a replacement arriving while its clicked popup still plays
        // its close animation keeps a slot in `shown` until it's gone; free
        // it from the popup's destruction if it ever shows
        if (shown.includes(record.id)) return;
        if (!historyOpen && Notifications.pops(record, shown.length, dnd, maxPopups)) {
            shown = Notifications.shownWith(shown, record.id);
            openCard("popup", String(record.id), { id: record.id }, place);
        } else {
            release(record.id, false);
        }
    }

    // How long a popup of this record stays (ms; 0 = until clicked)...
    function timeoutOf(record) {
        return Notifications.timeoutMs(record, fallbackMs);
    }

    // A popup closed: by hand (clicked) or not (timed out, history opened)...
    function popupDone(id, byHand) {
        shown = Notifications.shownWithout(shown, id);
        release(id, byHand);
    }

    // A left click on a notification (popup or history): on an app button
    // (`action`) it's that choice (read); elsewhere the default action, and
    // read unless a choice still waits...
    function leftClick(id, action) {
        if (action !== "") {
            invoke(id, action);
            return;
        }
        const record = live[id] || history.find(r => r.id === id);
        if (record && !Notifications.waitsForChoice(record)) history = Notifications.markedRead(history, id);
        invoke(id, "default");
    }

    // Removed from the history by the user...
    function dismiss(id) {
        history = Notifications.without(history, id);
        release(id, true);
    }

    // Run one of its actions (the default one is "default"), if it has it.
    // A non-resident notification closes after one (the app is told;
    // gone() cleans up)...
    function invoke(id, identifier) {
        const n = objects[id];
        if (!n) return;
        let ran = false;
        for (let i = 0; i < n.actions.length; i++) {
            if (n.actions[i].identifier !== identifier) continue;
            // An app button (not the default click) is a choice the history keeps...
            if (identifier !== "default") history = Notifications.markedChosen(history, id, n.actions[i].text);
            n.actions[i].invoke();
            ran = true;
        }
        if (ran && !n.resident && objects[id]) n.dismiss();
    }

    // Clear all: every notification in the history dismissed...
    function clearAll() {
        for (const r of history) dismiss(r.id);
    }

    // The history card opened or closed...
    function setHistoryOpen(open) {
        historyOpen = open;
    }

    function toggleDnd() {
        dnd = !dnd;
    }

    // Close the app's notification once nothing shows it any more —
    // dismissed (the user) or expired (time / pushed out)...
    function release(id, byUser) {
        const n = objects[id];
        if (!n || shown.includes(id) || history.some(r => r.id === id)) return;
        if (byUser) n.dismiss();
        else n.expire();
    }

    // The app's notification closed (by the app, an action, or us): gone
    // from everything; an open popup sees it leave `live` and closes...
    function gone(id) {
        const objectsLeft = Object.assign({}, objects);
        delete objectsLeft[id];
        objects = objectsLeft;
        const liveLeft = Object.assign({}, live);
        delete liveLeft[id];
        live = liveLeft;
        history = Notifications.afterClose(history, id);
        shown = Notifications.shownWithout(shown, id);
    }

    // A plain record of the notification (see Notifications.js), with its
    // icons and actions for the views...
    function recordOf(n) {
        const actions = [];
        for (let i = 0; i < n.actions.length; i++) actions.push({ identifier: n.actions[i].identifier, text: n.actions[i].text });
        return { id: n.id, appName: n.appName, appIcon: n.appIcon, desktopEntry: n.desktopEntry, image: n.image, summary: n.summary, body: n.body,
            urgency: Number(n.urgency), expireTimeout: n.expireTimeout, transient: n.transient, resident: n.resident,
            actions: actions, read: false };
    }
}
