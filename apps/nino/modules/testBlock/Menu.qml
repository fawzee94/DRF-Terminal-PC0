import QtQuick

// A test popup: 3, 40 or 5 rows by level (fit height), one highlighted. Keys come through key(event):
// ↑ ↓ move, → opens the next level beside it, ← closes this one, Enter
// closes the whole chain. A click opens the next level too.
Column {
    id: root

    required property var theme
    required property var args

    // Ask Nino for the next level, to close this popup, or the whole chain...
    signal openCard(string kind, string id, var args)
    signal done()
    signal closeAll()

    // The highlighted row, and how many rows this level has...
    property int current: 0
    readonly property int rows: [3, 40, 5][(args.depth - 1) % 3]

    Repeater {
        model: root.rows
        Text {
            required property int index
            text: `level ${root.args.depth} · row ${index + 1}`
            color: index === root.current ? root.theme.accent : root.theme.foreground
            font.family: root.theme.font.family
            font.pixelSize: 14
        }
    }

    // A key from Nino: true if this popup took it...
    function key(event) {
        if (event.key === Qt.Key_Up) current = Math.max(0, current - 1);
        else if (event.key === Qt.Key_Down) current = Math.min(rows - 1, current + 1);
        else if (event.key === Qt.Key_Right) openNext();
        else if (event.key === Qt.Key_Left) done();
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) closeAll();
        else return false;
        return true;
    }

    // Any click opens the next level...
    function tap(gesture, x, y) {
        openNext();
    }

    function openNext() {
        openCard("menu", String(args.depth + 1), { depth: args.depth + 1 });
    }
}
