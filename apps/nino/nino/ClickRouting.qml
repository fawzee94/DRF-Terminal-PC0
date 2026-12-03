import QtQuick
import "../lib"
import "../lib/Clicks.js" as Clicks

// Where Nino's clicks go. The surface reports a click; it becomes a gesture
// (single or double); the module under it takes it if it lists it, else
// the config's `clicks` command for that gesture runs.
Item {
    id: root

    // The surface reporting clicks and drags, and the card holding the
    // modules — both made elsewhere, handed in...
    required property var surface
    required property var body
    // The shown state's clicks: one shell command per gesture ("" = nothing)...
    readonly property var commands: body.stateConfig.clicks

    // A view's card-opening click (its module's card openOn) landed:
    // whoever holds the cards opens or closes it...
    signal cardToggled(string module, var card)

    // Surface → gestures. A drag starting drops a click still waiting for
    // its double...
    Connections {
        target: root.surface
        function onClicked(button, x, y) { doubles.tap(button, x, y); }
        function onDraggingChanged() { if (root.surface.dragging) doubles.cancel(); }
    }

    // Single or double: waits only where a double goes somewhere...
    DoubleClicks {
        id: doubles
        interval: Qt.styleHints.mouseDoubleClickInterval
        wantsDouble: (button, x, y) => root.isWired(Clicks.gestureName(button, true), x, y)
        onGesture: (name, x, y) => root.route(name, x, y)
    }

    CommandRunner { id: runner }

    // A module's card first (its openOn click), then the module, then the
    // config's command...
    function route(name, x, y) {
        const card = body.cardAt(x, y);
        if (card !== null && card.card.openOn === name) cardToggled(card.module, card.card);
        else if (!body.tapAt(name, x, y)) runner.run(commands[name]);
    }

    // Does this gesture at this spot reach a module or a command?
    function isWired(name, x, y) {
        return body.wantsTap(name, x, y) || commands[name] !== "";
    }
}
