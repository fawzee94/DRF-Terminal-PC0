// Notifications as plain records: how long a popup stays, whether it
// pops at all, the history (newest first, capped) and what's unread.
// Pure functions, no QML. A record is { id, appName, summary, body,
// urgency, expireTimeout, transient, resident, read, chosen } — urgency 0 low,
// 1 normal, 2 critical; expireTimeout in ms as the app asked (≤ 0: it
// didn't say; Quickshell hands the D-Bus value on as it came); chosen =
// the text of the app button picked (set once one is).

const critical = 2;

// How long a popup stays (ms); 0 = until closed by hand. Critical never
// goes on its own; otherwise the app's time, else `fallbackMs`...
function timeoutMs(record, fallbackMs) {
    if (record.urgency === critical) return 0;
    return record.expireTimeout > 0 ? record.expireTimeout : fallbackMs;
}

// Does a new notification pop up? Critical always; otherwise not during
// do-not-disturb, nor when `max` popups are already shown — held ones
// still wait, unread, in the history...
function pops(record, shownCount, dnd, max) {
    if (record.urgency === critical) return true;
    return !dnd && shownCount < max;
}

// The history after a notification arrives: newest first, at most `cap`.
// One with the same id (an app replacing its own) is swapped for it;
// a transient one is never kept (popup only)...
function recorded(history, record, cap) {
    if (record.transient) return history;
    return [record].concat(history.filter(r => r.id !== record.id)).slice(0, cap);
}

// Does it still wait for one of its app buttons to be chosen? Then only
// that choice reads it; a plain left click doesn't...
function waitsForChoice(record) {
    return record.chosen === undefined && record.actions.some(a => a.identifier !== "default");
}

// The history after a left click on one with no choice waiting (read, kept)...
function markedRead(history, id) {
    return history.map(r => r.id === id ? Object.assign({}, r, { read: true }) : r);
}

// The history after the user picks one of its app buttons: it records
// the button's text and is read...
function markedChosen(history, id, text) {
    return history.map(r => r.id === id ? Object.assign({}, r, { chosen: text, read: true }) : r);
}

// The history after the app's notification closed: gone, unless a
// button was chosen (it stays, showing the choice)...
function afterClose(history, id) {
    return history.filter(r => r.id !== id || r.chosen !== undefined);
}

// The history without one notification (dismissed from it)...
function without(history, id) {
    return history.filter(r => r.id !== id);
}

// How many notifications are unread (the icon's count)...
function unreadCount(history) {
    return history.filter(r => !r.read).length;
}

// The popups shown after one opens or closes (a list of ids, oldest first)...
function shownWith(shown, id) {
    return shown.includes(id) ? shown : shown.concat([id]);
}

function shownWithout(shown, id) {
    return shown.filter(s => s !== id);
}

// Popup clocks: id → { endsAt, left } (ms). Running: endsAt is when it
// goes. Paused (hovered): endsAt null, left = what it had left. Every
// function returns a new object, the old one untouched. `now` is handed
// in (Date.now() in QML), so these stay pure...
function clockStarted(clocks, id, ms, now) {
    const next = Object.assign({}, clocks);
    // No time (critical): no clock, it stays until clicked...
    if (ms > 0) next[id] = { endsAt: now + ms, left: 0 };
    else delete next[id];
    return next;
}

function clockPaused(clocks, id, now) {
    const clock = clocks[id];
    if (!clock || clock.endsAt === null) return clocks;
    return Object.assign({}, clocks, { [id]: { endsAt: null, left: Math.max(0, clock.endsAt - now) } });
}

// Resumed with what it had left, but never less than `minMs`...
function clockResumed(clocks, id, now, minMs) {
    const clock = clocks[id];
    if (!clock || clock.endsAt !== null) return clocks;
    return Object.assign({}, clocks, { [id]: { endsAt: now + Math.max(clock.left, minMs), left: 0 } });
}

function clockStopped(clocks, id) {
    const next = Object.assign({}, clocks);
    delete next[id];
    return next;
}

// When the next running clock goes (null: none running)...
function nextExpiry(clocks) {
    const ends = Object.values(clocks).map(c => c.endsAt).filter(e => e !== null);
    return ends.length === 0 ? null : Math.min(...ends);
}

// The ids whose time is up at `now`...
function expiredAt(clocks, now) {
    return Object.keys(clocks).filter(id => clocks[id].endsAt !== null && clocks[id].endsAt <= now).map(Number);
}

// Self-check, run with node and inside quickshell (lore.md L79)...
function runSelfCheck() {
    const note = (id, extra) => Object.assign({ id: id, appName: "a", summary: "s", body: "", urgency: 1,
        expireTimeout: -1, transient: false, resident: false, read: false }, extra || {});
    // Timeouts: the app's, else the fallback; critical never...
    assertEqual([timeoutMs(note(1), 5000), timeoutMs(note(1, { expireTimeout: 2500 }), 5000),
        timeoutMs(note(1, { expireTimeout: 0 }), 5000), timeoutMs(note(1, { urgency: 2, expireTimeout: 3000 }), 5000)],
        [5000, 2500, 5000, 0], "timeouts");
    // Popping: DND and a full stack hold it; critical always pops...
    assertEqual([pops(note(1), 0, false, 3), pops(note(1), 3, false, 3), pops(note(1), 0, true, 3),
        pops(note(1, { urgency: 2 }), 3, true, 3)], [true, false, false, true], "pops");
    // History: newest first, capped, replaced by id, transient skipped...
    let history = [];
    for (let i = 1; i <= 5; i++) history = recorded(history, note(i), 3);
    assertEqual(history.map(r => r.id), [5, 4, 3], "newest first, capped");
    history = recorded(history, note(4, { summary: "new" }), 3);
    assertEqual(history.map(r => r.id + r.summary), ["4new", "5s", "3s"], "replaced by id, moved up");
    assertEqual(recorded(history, note(9, { transient: true }), 3), history, "transient not kept");
    // Read and unread: the history is never edited in place...
    const before = JSON.stringify(history);
    assertEqual(unreadCount(markedRead(history, 5)), 2, "one read");
    // A choice waiting: a plain click doesn't read it; chosen, nothing waits...
    const asking = note(7, { actions: [{ identifier: "default", text: "" }, { identifier: "yes", text: "Yes" }] });
    assertEqual([waitsForChoice(note(6, { actions: [{ identifier: "default", text: "" }] })), waitsForChoice(asking),
        waitsForChoice(Object.assign({}, asking, { chosen: "Yes" }))], [false, true, false], "waits for a choice");
    assertEqual(without(history, 5).map(r => r.id), [4, 3], "dismissed");
    // A choice stays after the app closes it; an unchosen one goes...
    const chose = markedChosen(history, 5, "Yes");
    assertEqual([chose.find(r => r.id === 5).chosen, chose.find(r => r.id === 5).read], ["Yes", true], "chosen + read");
    assertEqual(afterClose(afterClose(chose, 5), 4).map(r => r.id), [5, 3], "chosen kept on close");
    assertEqual(JSON.stringify(history), before, "history untouched");
    // Shown popups: in order, no twice...
    assertEqual(shownWithout(shownWith(shownWith(shownWith([], 1), 2), 1), 1), [2], "shown list");
    // Clocks: one per notification; paused keeps what's left; resumed
    // with at least the minimum; no time (0) means no clock...
    let clocks = clockStarted({}, 1, 5000, 1000);
    clocks = clockStarted(clocks, 2, 3000, 1000);
    assertEqual([nextExpiry(clocks), clockStarted(clocks, 3, 0, 1000)[3]], [4000, undefined], "start, next, none");
    clocks = clockPaused(clocks, 2, 3500);
    assertEqual([clocks[2].endsAt, clocks[2].left, nextExpiry(clocks)], [null, 500, 6000], "paused keeps what's left");
    assertEqual(clockResumed(clocks, 2, 9000, 2000)[2].endsAt, 11000, "resumed: at least the minimum");
    assertEqual(clockResumed(clockPaused(clocks, 1, 1500), 1, 2000, 2000)[1].endsAt, 6500, "resumed: what was left");
    assertEqual([expiredAt(clocks, 5999), expiredAt(clocks, 6000)], [[], [1]], "expired");
    assertEqual([Object.keys(clockStopped(clocks, 1)), clockPaused(clocks, 9, 0), clockResumed(clocks, 1, 0, 2000)], [["2"], clocks, clocks],
        "stopped; pausing or resuming the wrong one changes nothing");
    console.log("Notifications self-check passed");
}

// Throw-on-mismatch: console.assert never fails a run (lore.md L38)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[Notifications self-check] ${label}: got ${a}, expected ${e}`);
}

// Only when run directly by node — `require` doesn't exist in QML...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
