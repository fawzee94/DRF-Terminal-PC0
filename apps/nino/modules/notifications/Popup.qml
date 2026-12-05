import QtQuick

// One notification popup (Nino opens it for the service's openCard): the
// notification's Box. Reads its record live from the service by id: a
// replacement shows here. Its time is the service's (one clock for all
// its copies): the pointer over it pauses it; time up → closed.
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

    // Gone elsewhere: close too...
    onRecordChanged: if (service && record === undefined) done()
    // Gone while the pointer is on it: the service stops counting it...
    Component.onDestruction: if (service && hoverHandler.hovered) service.hover(args.id, false)

    // The history opened: it shows everything, so popups go (still unread)...
    Connections {
        target: root.service
        function onHistoryOpenChanged() {
            if (!root.service.historyOpen) return;
            root.service.popupDone(root.args.id, false);
            root.done();
        }
    }

    // Done (time up, or any copy clicked): every copy closes...
    Connections {
        target: root.service
        function onPopupClosed(id) { if (id === root.args.id) root.done(); }
    }

    // The pointer over it pauses its time, off resumes it...
    HoverHandler {
        id: hoverHandler
        onHoveredChanged: if (root.service) root.service.hover(root.args.id, hovered)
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
}
