import QtQuick

// One notification popup (Nino opens it for the service's openCard): the
// notification's Box. Reads its record live from the service by id: a
// replacement shows here and starts the time again. Time up → closed.
// Left click runs the default action (read, unless a choice waits), or the
// app button clicked (that choice: read); right click just closes. Gone
// elsewhere (closed by the app) or the history opened → closed.
Item {
    id: root

    // The card contract: theme, the service, and { id }...
    required property var theme
    required property var services
    required property var args

    readonly property var service: services.notifications
    // Its record, or undefined once the notification is gone...
    readonly property var record: service ? service.live[args.id] : undefined

    // Ask Nino to close this card...
    signal done()

    // Gone elsewhere: close too; replaced: its time starts again...
    onRecordChanged: {
        if (!service) return;
        if (record === undefined) done();
        else startTime();
    }
    Component.onCompleted: if (record !== undefined) startTime()

    // The history opened: it shows everything, so popups go (still unread)...
    Connections {
        target: root.service
        function onHistoryOpenChanged() {
            if (!root.service.historyOpen) return;
            root.service.popupDone(root.args.id, false);
            root.done();
        }
    }

    // Time's up: the service hears it timed out, then the card closes...
    Timer {
        id: timer
        onTriggered: {
            root.service.popupDone(root.args.id, false);
            root.done();
        }
    }

    Box {
        id: box
        anchors.fill: parent
        record: root.record
        theme: root.theme
    }

    // Nino hands every click on the card here (card clicks rule)...
    function tap(gesture, x, y) {
        if (!service || !record) return;
        if (gesture === "left") service.leftClick(args.id, box.actionAt(x, y));
        // Clicked: closed (an action may have closed it already)...
        service.popupDone(args.id, true);
        done();
    }

    // Start its time from now (0 = stays until clicked: no timer)...
    function startTime() {
        if (!service) return;
        const ms = service.timeoutOf(record);
        timer.stop();
        timer.interval = Math.max(1, ms);
        if (ms > 0) timer.start();
    }
}
