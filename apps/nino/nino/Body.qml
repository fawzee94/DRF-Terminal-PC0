import QtQuick
import "../config"
import "../lib"
import "../lib/Cycle.js" as Cycle
import "../lib/WheelSteps.js" as WheelSteps
import "../lib/Recipe.js" as Recipe
import "AnimationStyles.js" as AnimationStyles
import "Deck.js" as Deck

// Nino's content: a box in one of config's named states
// holding the card (Card). Where it sits and which window holds it is
// MultiScreenSurface's job; Cues scale, fade and squish this box.
Item {
    id: root

    // Starts from config; setting it (IPC) replaces the config link for
    // good, so a reload won't undo a state chosen by hand...
    property string stateName: ConfigLoader.data.state
    // The module services, handed on to every card's modules...
    property var moduleServices: null
    // Cell outlines on every card: starts from config, flipped by IPC
    // toggleDebugGrid, back to config's value on each reload...
    property bool debugGrid: ConfigLoader.data.debugGrid
    Connections {
        target: ConfigLoader
        function onDataChanged() { root.debugGrid = ConfigLoader.data.debugGrid; }
    }
    // This state's box (width/height/radius) and grid — re-read on reload, so edited
    // values still apply...
    readonly property var stateConfig: ConfigLoader.data.states[shownState]
    // Overflow flock: Nino is the flock's leader, an empty card (its pages
    // fly around it, FlockView), clicked through the flock's own clicks...
    readonly property bool leads: stateConfig.overflow === "flock"
    readonly property var cardConfig: leads ? Object.assign({}, stateConfig, { modules: [], overflow: "none" }) : stateConfig
    readonly property var clicks: leads ? stateConfig.flock.clicks : stateConfig.clicks
    // The state names config has, in config order...
    readonly property var stateNames: Object.keys(ConfigLoader.data.states)
    // The state actually shown: stateName if config has it, else the first
    // (also when a reload removes the current one)...
    readonly property string shownState: stateNames.indexOf(stateName) !== -1 ? stateName : (stateNames[0] || "")
    // A name was asked for that config doesn't have...
    readonly property bool stateMissing: stateName !== "" && stateName !== shownState
    onStateMissingChanged: warnStateMissing()
    // The box's corner radius, written by the morph. Each corner starts as
    // it; Cues bind them while squishing against an edge...
    property real radius: 0
    property real topLeftRadius: radius
    property real topRightRadius: radius
    property real bottomLeftRadius: radius
    property real bottomRightRadius: radius

    // Deck: the card shown, the wheel collected towards the next notch, and
    // the card the running turn is heading to...
    property int page: 0
    property real wheelTotal: 0
    property int turnTarget: 0
    readonly property var deckSettings: ConfigLoader.data.animations.deck
    // Colours and font, as the front card hands them to views...
    readonly property var theme: front.theme
    // How far through a turn the card is (0 rest → 1 fully away) and which
    // way it goes (1 forward, −1 back: the same motion mirrored)...
    property real turn: 0
    property int turnDirection: 1
    // Which deck style plays (only when this state is a deck)...
    readonly property bool stacks: deckSettings.style === "stack" && stateConfig.overflow === "deck"
    readonly property bool tucks: deckSettings.style === "tuck"
    // The front card's look this moment: stack and tuck move it, flip
    // only rotates it (below)...
    readonly property var frontLook: stacks ? Deck.stackLook(0, turn, height)
        : tucks ? Deck.tuckLook(turn, turnDirection, height)
        : { x: 0, y: 0, scale: 1, z: 0 }
    // Room around the box for a stack turn's card, up and right by a
    // height (a little more for its smoothed edge)...
    readonly property real reach: Deck.offDistance(height) + 2
    // Stack, mid-turn: two cards overlap, so the deck is drawn as one picture
    // (see the deck below). At rest it isn't: a picture blurs a little...
    readonly property bool turnPicture: stacks && turnBusy
    // A turn is playing: the wheel waits...
    readonly property bool turnBusy: turning.running || stackForward.running || stackBack.running

    // Width, height and radius are written by this morph, never bound
    // (lore.md L51). Its first size snaps — launch is a separate cue...
    property Tween sizeMorph: Tween {
        target: root
        // Only the box's own fields — the grid ones aren't the box's to animate...
        to: ({ width: root.stateConfig.width, height: root.stateConfig.height, radius: root.stateConfig.radius })
        durationMs: AnimationStyles.durationMs(ConfigLoader.data.animations.stateChange)
        curve: ConfigLoader.data.animations.stateChange.curve
    }

    // The deck: every card. During a stack turn it's drawn as one picture
    // with the cards solid inside, so the card on top hides the one under
    // it, and the picture as a whole gets the background's transparency
    // back. Only then: a picture lands between screen pixels and blurs.
    // Bigger than the box (by `reach` each side) so the card out of the
    // box still draws...
    Item {
        id: deck
        x: -root.reach
        y: -root.reach
        width: root.width + 2 * root.reach
        height: root.height + 2 * root.reach
        layer.enabled: root.turnPicture
        opacity: root.turnPicture ? Qt.color(ConfigLoader.data.background).a : 1

        // Stack: the next card (wrapping round), right under the front one,
        // shown only during a turn...
        Repeater {
            model: root.stacks && front.pageCount > 1 ? 1 : 0
            delegate: Card {
                readonly property var look: Deck.stackLook(1, root.turn, root.height)
                visible: root.turnBusy
                x: root.reach
                y: root.reach
                width: root.width
                height: root.height
                stateConfig: root.stateConfig
                moduleServices: root.moduleServices
                debugGrid: root.debugGrid
                radius: root.radius
                solid: root.turnPicture
                page: (root.page + 1) % front.pageCount
                z: look.z
                transform: [
                    Translate { x: look.x; y: look.y },
                    Scale { origin.x: root.width / 2; origin.y: root.height / 2; xScale: look.scale; yScale: look.scale }
                ]
            }
        }

        // The card in front, filling the box...
        Card {
            id: front
            x: root.reach
            y: root.reach
            width: root.width
            height: root.height
            solid: root.turnPicture
            stateConfig: root.cardConfig
            moduleServices: root.moduleServices
            debugGrid: root.debugGrid
            radius: root.radius
            topLeftRadius: root.topLeftRadius
            topRightRadius: root.topRightRadius
            bottomLeftRadius: root.bottomLeftRadius
            bottomRightRadius: root.bottomRightRadius
            page: root.page
            // In front of the cards behind, except while a stack turn drops it
            // to the back...
            z: root.frontLook.z
            // The turn's motion: moved and scaled by its look, and flip rotates
            // it on the vertical axis (0° unless flip plays)...
            transform: [
                Translate { x: root.frontLook.x; y: root.frontLook.y },
                Scale {
                    origin.x: root.width / 2
                    origin.y: root.height / 2
                    xScale: root.frontLook.scale
                    yScale: xScale
                },
                Rotation {
                    origin.x: root.width / 2
                    origin.y: root.height / 2
                    axis { x: 0; y: 1; z: 0 }
                    angle: root.deckSettings.style === "flip" ? root.turnDirection * 90 * root.turn : 0
                }
            ]
        }
    }

    // A turn: away over half the time, the new card swapped in, back over
    // the other half...
    SequentialAnimation {
        id: turning
        NumberAnimation {
            target: root
            property: "turn"
            from: 0
            to: 1
            duration: AnimationStyles.durationMs(root.deckSettings) / 2
            // Look the curve up by name: Easing["InOutQuad"] is Easing.InOutQuad...
            easing.type: Easing[Recipe.easingName(root.deckSettings.curve)]
        }
        ScriptAction { script: root.page = root.turnTarget }
        NumberAnimation {
            target: root
            property: "turn"
            from: 1
            to: 0
            duration: AnimationStyles.durationMs(root.deckSettings) / 2
            easing.type: Easing[Recipe.easingName(root.deckSettings.curve)]
        }
    }

    // Stack forward: the whole turn, then the front card shows the next
    // card and the one under it hides — the same card in the same place,
    // so nothing jumps...
    SequentialAnimation {
        id: stackForward
        NumberAnimation {
            target: root
            property: "turn"
            from: 0
            to: 1
            duration: AnimationStyles.durationMs(root.deckSettings)
            easing.type: Easing[Recipe.easingName(root.deckSettings.curve)]
        }
        ScriptAction {
            script: {
                root.page = root.turnTarget;
                root.turn = 0;
            }
        }
    }

    // Stack back: the forward turn played backwards, from a deck already
    // one card back (set by turnTo)...
    NumberAnimation {
        id: stackBack
        target: root
        property: "turn"
        from: 1
        to: 0
        duration: AnimationStyles.durationMs(root.deckSettings)
        easing.type: Easing[Recipe.easingName(root.deckSettings.curve)]
    }

    // A new state or a reload: back to the first card, mid-turn or not...
    onStateConfigChanged: {
        turning.stop();
        stackForward.stop();
        stackBack.stop();
        turn = 0;
        page = 0;
        wheelTotal = 0;
    }
    // Fewer cards now (item modules: windows closed) — a page past the end
    // moves back to the last card, so the wheel and the stack card never
    // point at a card that isn't there. Never mid-turn: after it ends...
    Connections {
        target: front
        function onPageCountChanged() { root.keepPageInRange(); }
    }
    onTurnBusyChanged: keepPageInRange()

    // The pointer is over Nino (a flock's leader: the flock holds still)...
    readonly property bool hovered: hover.hovered
    HoverHandler { id: hover }

    // The wheel scrolls the modules, or turns the deck's cards; with
    // overflow none or flock it isn't taken at all...
    WheelHandler {
        target: null
        // Every device: on Wayland a mouse wheel can arrive as an unknown
        // device, which the default (mouse, touchpad) silently drops (lore.md L70)...
        acceptedDevices: PointerDevice.AllDevices
        enabled: root.stateConfig.overflow === "scroll" || root.stateConfig.overflow === "deck"
        onWheel: event => {
            if (root.stateConfig.overflow === "scroll") front.scrollBy(root.wheelPixels(event));
            else root.deckWheel(event);
        }
    }

    // A gesture at (x, y) goes to the card in front...
    function tapAt(gesture, x, y) {
        return front.tapAt(gesture, x, y);
    }

    // The module under (x, y) on the card in front, if it has a context
    // card: { module, card }, else null...
    function cardAt(x, y) {
        return front.cardAt(x, y);
    }

    // A module's parsed module.json, or null (asked by IPC, which may name
    // a module the shown state doesn't list)...
    function readManifest(name) {
        return front.readManifest(name);
    }

    // Would the card in front take this gesture?
    function wantsTap(gesture, x, y) {
        return front.wantsTap(gesture, x, y);
    }

    // How far one wheel event scrolls (px, down = positive): one row per
    // notch (120). A touchpad sends fractions of a notch, so it scrolls in
    // proportion. Not pixelDelta: a mouse reports a few px per notch too...
    function wheelPixels(event) {
        return -event.angleDelta.y / 120 * (stateConfig.cellHeight + stateConfig.cellGap);
    }

    // Deck: collect the wheel into notches; each notch turns one card (down
    // = forward, up = back, stopping at the last and the first). The wheel
    // during a turn is dropped, not saved up...
    function deckWheel(event) {
        if (turnBusy) {
            wheelTotal = 0;
            return;
        }
        const collected = WheelSteps.accumulate(wheelTotal, event.angleDelta.y, 120);
        wheelTotal = collected.rest;
        if (collected.steps === 0) return;
        // Wheel down is a negative delta...
        const direction = collected.steps < 0 ? 1 : -1;
        const next = WheelSteps.nextPage(page, front.pageCount, direction);
        if (next !== page) turnTo(next, direction);
    }

    // The page, pulled back onto the last card if it's past it (not mid-turn)...
    function keepPageInRange() {
        if (turnBusy) return;
        const last = Math.max(0, front.pageCount - 1);
        if (page > last) page = last;
    }

    // Show another card: at once for style "none", else play the turn...
    function turnTo(next, direction) {
        if (deckSettings.style === "none") {
            page = next;
            return;
        }
        turnDirection = direction;
        turnTarget = next;
        if (!stacks) {
            turning.restart();
        } else if (direction > 0) {
            stackForward.restart();
        } else {
            // Start where a forward turn into this card ends, and play it back...
            page = next;
            turn = 1;
            stackBack.restart();
        }
    }

    // Step to the next state in config's stateCycle (empty: every state)...
    function cycleState() {
        const cycle = ConfigLoader.data.stateCycle.length > 0 ? ConfigLoader.data.stateCycle : stateNames;
        const name = Cycle.step(cycle, shownState, stateNames, "stateCycle");
        if (name !== "") setState(name);
    }

    // Cell outlines on / off (until the next reload)...
    function toggleDebugGrid() {
        debugGrid = !debugGrid;
    }

    // Switch state by name, refusing anything config wouldn't accept...
    function setState(name) {
        if (stateNames.indexOf(name) === -1) {
            console.warn(`[Body] "${name}" is not one of ${stateNames.join(" | ")}`);
            return;
        }
        stateName = name;
    }

    // Say which state is shown instead of the missing one...
    function warnStateMissing() {
        if (stateMissing) console.warn(`[Body] state "${stateName}" not in config's states, showing "${shownState}"`);
    }
}
