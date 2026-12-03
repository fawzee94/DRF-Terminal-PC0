import QtQuick
import "Clicks.js" as Clicks

// Turns taps into gestures: "left", "doubleLeft", ... A single click waits
// `interval` ms only where a double is possible (wantsDouble says so);
// elsewhere it fires at once. Reusable: everything is handed in.
Item {
    id: root

    // How long a single click waits for its double, in ms...
    property int interval: 400
    // (button, x, y) → is a double wired for this button at this spot?
    property var wantsDouble: (button, x, y) => false
    // The tap waiting for its double ({ button, at, x, y }), or null...
    property var pending: null

    // A finished gesture, at the spot it was clicked...
    signal gesture(string name, real x, real y)

    // Nobody clicked again in time: the waiting tap was a single...
    Timer {
        id: timer
        interval: root.interval
        onTriggered: root.flush()
    }

    // A click was released at (x, y) — button is "left", "middle" or "right"...
    function tap(button, x, y) {
        const step = Clicks.onTap(pending, { button: button, at: Date.now(), x: x, y: y }, interval, wantsDouble(button, x, y));
        pending = step.pending;
        if (pending !== null) timer.restart();
        else timer.stop();
        send(step.fireOld);
        send(step.fire);
    }

    // The waiting tap fires as a single...
    function flush() {
        const old = pending;
        pending = null;
        if (old !== null) send({ name: old.button, x: old.x, y: old.y });
    }

    // Drop the waiting tap without firing it — a drag started...
    function cancel() {
        timer.stop();
        pending = null;
    }

    function send(e) {
        if (e !== null) gesture(e.name, e.x, e.y);
    }
}
