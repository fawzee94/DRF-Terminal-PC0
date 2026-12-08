import QtQuick
import "../config"
import "../lib"
import "AnimationStyles.js" as AnimationStyles

// Nino's feedback: a small animation whenever something happens to it —
// a pulse when the position state changes, a hold while it's picked up
// for a drag, its launch and close, and a squish against a monitor edge
// when it's pushed across. Each cue has its own channel (scale, opacity);
// the body shows the channels multiplied together, so cues stack instead
// of fighting (a bump while held settles back to the held zoom). The
// squish has its own stretch and corners on top. Cues never touch the
// body's real size.
QtObject {
    id: root

    // Nino's box, whose scale/opacity this sets...
    required property var body
    // Where Nino sits (target, screen, contact) — a switch is a pulse...
    required property var placement
    // The multi-screen surface — its `dragging` is the hold...
    required property var surface
    // This file's slice of config...
    readonly property var settings: ConfigLoader.data.animations
    // Set by close(): Nino is on its way out...
    property bool closing: false
    // Nino is in its first spot (with a switch needing the cursor, that
    // waits for the first reading)...
    readonly property bool inPlace: placement.placed
    // The launch animation has started (it only ever plays once)...
    property bool launched: false
    // Hidden (IPC toggleHidden): on its way out or gone, still running...
    property bool hidden: false
    // Covered (handed in: the deck view is open on Nino's screen): out of
    // sight like hidden, but nothing else stops — it comes back by itself...
    property bool covered: false
    // Out of sight, for either reason...
    readonly property bool away: hidden || covered
    // Going away or coming back plays the close / launch style (not
    // before the first launch, which plays its own)...
    onAwayChanged: {
        if (closing || !launched) return;
        if (away) playAway();
        else playBack();
    }
    // The hide cue has finished: the body isn't drawn at all...
    property bool gone: false

    // One channel per cue, all resting at 1...
    property QtObject pulseChannel: QtObject { property real scale: 1; property real opacity: 1 }
    property QtObject holdChannel: QtObject { property real scale: 1; property real opacity: 1 }
    property QtObject lifeChannel: QtObject { property real scale: 1; property real opacity: 1 }
    // The edge squish: stretch across/along the edge, how square the
    // corners on the pressed side are (0 round → 1 square), which side...
    property QtObject pressChannel: QtObject {
        property real scaleX: 1
        property real scaleY: 1
        property real flatten: 0
        property string side: ""
    }

    // The close animation has finished — whoever owns the shell exits...
    signal closed()

    // Start in the launch style's start look, and play it once in place.
    // The squish's stretch goes on the body as a transform...
    Component.onCompleted: {
        body.transform = [pressScale];
        launch();
    }
    onInPlaceChanged: if (inPlace) playLaunch()

    // The body shows every channel at once: multiplied, so 1 = no effect...
    property Binding scaleBinding: Binding {
        target: root.body
        property: "scale"
        value: root.pulseChannel.scale * root.holdChannel.scale * root.lifeChannel.scale
    }
    property Binding opacityBinding: Binding {
        target: root.body
        property: "opacity"
        value: root.pulseChannel.opacity * root.holdChannel.opacity * root.lifeChannel.opacity
    }

    // Stretches the body, pinned to the pressed edge so it squishes into
    // it rather than away from it...
    property Scale pressScale: Scale {
        origin.x: root.pressChannel.side === "right" ? root.body.width : 0
        origin.y: root.pressChannel.side === "bottom" ? root.body.height : 0
        xScale: root.pressChannel.scaleX
        yScale: root.pressChannel.scaleY
    }

    // Corners on the pressed side go square as the squish grows (splat).
    // Always bound, so a size morph's new radius still comes through...
    property Binding topLeftCorner: Binding { target: root.body; property: "topLeftRadius"; value: root.cornerRadius("left", "top") }
    property Binding topRightCorner: Binding { target: root.body; property: "topRightRadius"; value: root.cornerRadius("right", "top") }
    property Binding bottomLeftCorner: Binding { target: root.body; property: "bottomLeftRadius"; value: root.cornerRadius("left", "bottom") }
    property Binding bottomRightCorner: Binding { target: root.body; property: "bottomRightRadius"; value: root.cornerRadius("right", "bottom") }

    // Eases the squish back to rest: after a pop (the spring-open), or
    // when the push stops short...
    property Tween pressRelease: Tween {
        target: root.pressChannel
        snapFirst: false
        durationMs: AnimationStyles.durationMs(root.settings.screenCross)
        curve: root.settings.screenCross.curve
    }

    // The surface reports the push live, and the pop...
    property Connections pushWatch: Connections {
        target: root.surface
        function onPushAmountChanged() { root.pushed(); }
        function onCrossed(side) { root.popped(side); }
    }

    property Pulse statePulse: Pulse {
        target: root.pulseChannel
        recipe: AnimationStyles.recipe("placementChange", root.settings.placementChange.style)
        durationMs: AnimationStyles.durationMs(root.settings.placementChange)
        curve: root.settings.placementChange.curve
    }

    property Hold dragHold: Hold {
        target: root.holdChannel
        recipe: AnimationStyles.recipe("dragHold", root.settings.dragHold.style)
        durationMs: AnimationStyles.durationMs(root.settings.dragHold)
        curve: root.settings.dragHold.curve
        active: root.surface.dragging
    }

    // Gone: nothing drawn, whatever the close style left behind...
    property Binding shownBinding: Binding {
        target: root.body
        property: "visible"
        value: !root.gone
    }

    // Launch and close share one channel: launch plays from the style's
    // start look back to rest, close from rest to the style's end look.
    // Timing follows whichever one is playing...
    property Tween life: Tween {
        target: root.lifeChannel
        snapFirst: false
        // Hiding plays like closing, showing like launching...
        readonly property bool outward: root.closing || root.away
        durationMs: AnimationStyles.durationMs(outward ? root.settings.close : root.settings.launch)
        curve: outward ? root.settings.close.curve : root.settings.launch.curve
        onFinished: {
            if (root.closing) root.closed();
            else if (root.away) root.gone = true;
        }
    }

    // Safety net: no cursor reading in time (e.g. mmsg failing) — appear
    // wherever Nino is rather than stay invisible...
    property Timer launchFallback: Timer {
        interval: 1000
        running: true
        onTriggered: root.playLaunch()
    }

    // Every switch of target, screen or contact gets a pulse...
    property Connections stateWatch: Connections {
        target: root.placement
        function onTargetChanged() { root.statePulse.play(); }
        function onScreenChanged() { root.statePulse.play(); }
        function onContactChanged() { root.statePulse.play(); }
    }

    // Live squish while pushed; pushed no more (and no pop) eases back.
    // Style "none" (e.g. reloaded mid-squish) goes straight back to rest...
    function pushed() {
        if (settings.screenCross.style === "none" || surface.pushAmount <= 0) {
            pressRelease.to = { scaleX: 1, scaleY: 1, flatten: 0 };
            return;
        }
        const s = settings.screenCross;
        const popDistance = surface.dragging ? s.dragPopDistance : s.followPopDistance;
        // 0 → nothing, the pop distance → the most it squishes...
        const k = popDistance > 0 ? Math.min(surface.pushAmount / popDistance, 1) * maxSquish() : maxSquish();
        pressRelease.stop();
        squish(k, surface.pushSide);
    }

    // Popped onto another screen: start fully squished against the edge it
    // came through, then spring open...
    function popped(side) {
        if (settings.screenCross.style === "none") return;
        squish(maxSquish(), side);
        pressRelease.to = { scaleX: 1, scaleY: 1, flatten: 0 };
    }

    // Squished by k against a side: thinner across the edge, taller along it...
    function squish(k, side) {
        const across = side === "left" || side === "right";
        pressChannel.side = side;
        pressChannel.scaleX = across ? 1 - k : 1 + 0.7 * k;
        pressChannel.scaleY = across ? 1 + 0.7 * k : 1 - k;
        pressChannel.flatten = maxSquish() > 0 ? k / maxSquish() : 0;
    }

    // Config's limit, capped so Nino never squishes to nothing...
    function maxSquish() {
        return Math.min(settings.screenCross.maxSquish, 0.9);
    }

    // A corner's radius: flattened if either of its sides is pressed...
    function cornerRadius(sideA, sideB) {
        const pressed = pressChannel.side === sideA || pressChannel.side === sideB;
        return body.radius * (pressed ? 1 - pressChannel.flatten : 1);
    }

    // Jump to the launch style's start look; play now if already in place...
    function launch() {
        const recipe = AnimationStyles.recipe("launch", settings.launch.style);
        for (const step of recipe) lifeChannel[step.property] = step.to;
        if (inPlace) playLaunch();
    }

    // Play from the start look back to rest — once only...
    function playLaunch() {
        if (launched) return;
        launched = true;
        // Away before the first launch: stay out — coming back plays its own...
        if (away) return;
        life.to = restValues(AnimationStyles.recipe("launch", settings.launch.style));
    }

    // Hidden ⇄ shown...
    function toggleHidden() {
        if (hidden) show();
        else hide();
    }

    // Play the close style, then signal closed. Only the first call
    // counts — a second quit mid-close changes nothing. Hidden, there's
    // nothing to see: closed at once...
    function close() {
        if (closing) return;
        closing = true;
        if (away) {
            closed();
            return;
        }
        life.to = awayValues(AnimationStyles.recipe("close", settings.close.style));
    }

    // Hidden: out of sight (playAway), still running...
    function hide() {
        if (hidden || closing) return;
        hidden = true;
    }

    // Shown again (playBack, unless still covered)...
    function show() {
        if (!hidden || closing) return;
        hidden = false;
    }

    // Play the close style without exiting; gone once it ends...
    function playAway() {
        life.to = awayValues(AnimationStyles.recipe("close", settings.close.style));
    }

    // Drawn again, playing the launch style from its start look — any
    // time, unlike the first launch. The channel starts from rest, so a
    // close style the launch style doesn't undo leaves nothing behind...
    function playBack() {
        gone = false;
        const recipe = AnimationStyles.recipe("launch", settings.launch.style);
        lifeChannel.scale = 1;
        lifeChannel.opacity = 1;
        for (const step of recipe) lifeChannel[step.property] = step.to;
        life.to = restValues(recipe);
    }

    // { property: rest } for each recipe step...
    function restValues(recipe) {
        const values = {};
        for (const step of recipe) values[step.property] = step.rest;
        return values;
    }

    // { property: to } for each recipe step...
    function awayValues(recipe) {
        const values = {};
        for (const step of recipe) values[step.property] = step.to;
        return values;
    }
}
