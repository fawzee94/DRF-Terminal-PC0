import QtQuick
import "Recipe.js" as Recipe

// The transition shape: whenever `to` changes, animates the target's
// properties from wherever they are now to the new values, then stays.
// Owns those properties — nothing else may bind them (lore.md L51).
// Reusable: handed everything, no project config.
QtObject {
    id: root

    // The object whose properties are animated...
    property var target: null
    // Where to go: property name → value, e.g. { width: 320, height: 200 }...
    property var to: null
    // How long the trip takes, and the curve it follows (Qt easing name in
    // lower camel case, e.g. "outCubic")...
    property int durationMs: 250
    property string curve: "linear"
    // True: the very first `to` is written straight on, no animation —
    // something showing its starting size shouldn't grow in from nothing...
    property bool snapFirst: true
    // Where this trip started, and how far along it is (0 → 1)...
    property var from: ({})
    property real progress: 0
    // Whether a `to` has been seen yet (for snapFirst)...
    property bool started: false

    // The trip reached `to` (also fires for a 0 ms trip)...
    signal finished()

    onToChanged: begin()
    onProgressChanged: apply()
    // Changed-handlers don't fire for starting values, so begin once here
    // (begin() ignores a second call for the same snap)...
    Component.onCompleted: if (!started) begin()

    // Runs `progress` from 0 to 1 along the curve...
    property NumberAnimation animation: NumberAnimation {
        target: root
        property: "progress"
        from: 0
        to: 1
        duration: root.durationMs
        // Look the curve up by name: Easing["OutCubic"] is Easing.OutCubic...
        easing.type: Easing[Recipe.easingName(root.curve)]
        onFinished: root.finished()
    }

    // A new `to`: snap if it's the first and snapFirst says so, otherwise
    // start a trip from the current values...
    function begin() {
        if (!target || !to) return;
        if (snapFirst && !started) {
            started = true;
            write(to);
            return;
        }
        started = true;
        from = currentValues();
        animation.stop();
        progress = 0;
        animation.start();
    }

    // Halt a trip where it is...
    function stop() {
        animation.stop();
    }

    // Put this progress's values on the target...
    function apply() {
        if (!target || !to) return;
        write(Recipe.between(from, to, progress));
    }

    // The target's present value of every property `to` names...
    function currentValues() {
        const values = {};
        for (const key of Object.keys(to)) values[key] = target[key];
        return values;
    }

    // Assign each value onto the target...
    function write(values) {
        for (const key of Object.keys(values)) target[key] = values[key];
    }
}
