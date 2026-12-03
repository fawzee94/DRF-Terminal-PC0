import QtQuick

// The chase shape: travels toward a point that may keep moving, with no
// fixed duration. Each drawn frame asks a step function where to go
// next, until the step says it has landed. Works on a point, not a
// property: whoever owns it decides what "being at a point" means.
// Reusable: handed everything, no project config.
QtObject {
    id: root

    // One frame of travel: (pos, target, velocity, dt, settings) →
    // { x, y, velocity, done }, e.g. a wrapper round Glide.glideStep...
    property var step: null
    // Whatever the step function needs (speeds, easing...)...
    property var settings: ({})
    // Where the chase is heading, where it has got to, and how fast...
    property var target: null
    property var pos: null
    property real velocity: 0
    // True while chasing...
    readonly property bool running: frames.running

    // A new point to show, once per frame...
    signal stepped(real x, real y)

    // Runs once per drawn frame while chasing...
    property FrameAnimation frames: FrameAnimation {
        onTriggered: root.frame(frameTime)
    }

    // Head for `to`. Not already chasing: start from `from`, at rest.
    // Mid-chase: just retarget, keeping the current speed...
    function chaseTo(from, to) {
        if (!frames.running) {
            pos = from;
            velocity = 0;
        }
        target = to;
        frames.start();
    }

    // One frame: step, report the point, stop once landed. A long stall
    // (e.g. a hidden frame) counts as 0.1 s, so it never leaps the gap...
    function frame(dt) {
        const next = step(pos, target, velocity, Math.min(dt, 0.1), settings);
        pos = { x: next.x, y: next.y };
        velocity = next.velocity;
        stepped(next.x, next.y);
        if (next.done) stop();
    }

    // Halt where it is...
    function stop() {
        frames.stop();
        velocity = 0;
    }
}
