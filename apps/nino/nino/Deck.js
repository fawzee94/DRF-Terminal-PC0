// Where Nino's deck cards sit during a turn. Pure functions over the
// card's height; each answer is a look { x, y, scale, z } — x, y in px
// (right and down = positive), scale about the card's centre, z for
// stacking.
//
// Stack: the next card sits exactly under the front one (shown only
// during a turn); the front card slides off and comes back behind it.

// Where a card rests: in the box, unmoved...
const REST = { x: 0, y: 0, scale: 1, z: 0 };

// Stack style, a card's look `t` of the way through a forward turn (0 → 1).
// The front card (k 0) slides off up-right, diagonally, for the first half,
// then comes back down the same diagonal, behind the next card (k 1), which
// waits under it the whole time. Going back plays the same, t from 1 to 0...
function stackLook(k, t, height) {
    if (k > 0) return { x: 0, y: 0, scale: 1, z: -1 };
    // Far enough up (and as far right) to clear the box...
    const away = offDistance(height);
    const off = { x: away, y: -away, scale: 1, z: 0 };
    // In front while leaving, behind the next card on its way back...
    if (t <= 0.5) return blend(REST, off, t * 2);
    const look = blend(off, REST, t * 2 - 1);
    return { x: look.x, y: look.y, scale: look.scale, z: -2 };
}

// How far a stack turn carries the front card, up and right (px)...
function offDistance(height) {
    return height;
}

// Tuck style, the front card `t` of the way away (0 rest → 1 fully away):
// up by half its height (down when going back, direction −1), a quarter smaller...
function tuckLook(t, direction, height) {
    return { x: 0, y: -direction * t * height * 0.5, scale: 1 - 0.25 * t, z: 0 };
}

// Straight-line blend of two looks (z taken from the start)...
function blend(from, to, t) {
    return { x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t, scale: from.scale + (to.scale - from.scale) * t, z: from.z };
}

// Guarded the way lore.md L39 asks: `module` doesn't exist in QML's JS engine...
if (typeof module !== "undefined") {
    module.exports = { stackLook, offDistance, tuckLook };
}

// ---- Self-check (run: node nino/Deck.js) ----

function runSelfCheck() {
    // Front card: rest, off up-right at half way, back at rest, behind, at the end...
    assertLook(stackLook(0, 0, 100), { x: 0, y: 0, scale: 1, z: 0 }, "front at rest");
    assertLook(stackLook(0, 0.25, 100), { x: 50, y: -50, scale: 1, z: 0 }, "front on the diagonal");
    assertLook(stackLook(0, 0.5, 100), { x: 100, y: -100, scale: 1, z: 0 }, "front off up-right");
    assertLook(stackLook(0, 0.75, 100), { x: 50, y: -50, scale: 1, z: -2 }, "coming back, same diagonal");
    assertLook(stackLook(0, 1, 100), { x: 0, y: 0, scale: 1, z: -2 }, "front ends under the next card");
    // The next card waits under the front one, between its two z's...
    assertLook(stackLook(1, 0.3, 100), { x: 0, y: 0, scale: 1, z: -1 }, "next card stays put");
    assertEqual(stackLook(0, 0.4, 100).z > stackLook(1, 0.4, 100).z, true, "leaving: in front");
    assertEqual(stackLook(0, 0.6, 100).z < stackLook(1, 0.6, 100).z, true, "coming back: behind");
    assertLook(tuckLook(1, 1, 100), { x: 0, y: -50, scale: 0.75, z: 0 }, "tuck up");
    assertLook(tuckLook(1, -1, 100), { x: 0, y: 50, scale: 0.75, z: 0 }, "tuck back: down");
    console.log("Deck self-check passed");
}

// Looks compared to 6 decimals (blends aren't always exact in binary)...
function assertLook(actual, expected, label) {
    const round = look => ({ x: +look.x.toFixed(6), y: +look.y.toFixed(6), scale: +look.scale.toFixed(6), z: look.z });
    assertEqual(round(actual), round(expected), label);
}

function assertEqual(actual, expected, label) {
    if (JSON.stringify(actual) !== JSON.stringify(expected)) throw new Error(`[Deck self-check] ${label}: got ${JSON.stringify(actual)}, expected ${JSON.stringify(expected)}`);
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
