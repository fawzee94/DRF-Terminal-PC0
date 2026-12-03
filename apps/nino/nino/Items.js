// Item entries: a config entry whose view is an item view turns into one
// grid entry per item its source publishes; keyed slots follow the keys.
// Pure functions.

// The grid entries: each resolved entry (nulls skipped) keyed "<index>";
// an item entry instead becomes one copy per item of its list in
// `itemLists` ({ <entry index>: [{ key, data }] }), keyed
// "<index>:<item key>" and handed `item` — or, for an item carrying a
// (resolved) `separator`, that separator in its place. A fullRow item
// entry's items share rows, fenced off by breaks. No list → no items. A key twice
// in one list: the first one counts. New objects; nothing handed in is edited...
function expand(entries, itemLists) {
    const out = [];
    for (const e of entries) {
        if (e === null) continue;
        if (e.items === "") {
            out.push(Object.assign({}, e, { key: `${e.index}` }));
            continue;
        }
        const seen = {};
        const first = out.length;
        for (const it of itemLists[e.index] || []) {
            const key = `${e.index}:${it.key}`;
            if (seen[key]) continue;
            seen[key] = true;
            // A separator the source put between items stands as itself...
            // (its look is in the key: a changed separator is a new slot, never a stale one)...
            if (it.separator) out.push(Object.assign({}, it.separator, { key: `${key}~${separatorTag(it.separator)}`, index: e.index }));
            else out.push(Object.assign({}, e, { key: key, item: it.data, fullRow: false }));
        }
        // fullRow: the whole group owns its rows — fenced breaks around it...
        if (e.fullRow && out.length > first) {
            out.splice(first, 0, groupBreak(e.index, "open"));
            out.push(groupBreak(e.index, "close"));
        }
    }
    return out;
}

// A separator's kind, style and fence as one short text, e.g. "row/line/true"...
function separatorTag(sep) {
    return `${sep.separator}/${sep.style}/${sep.fence}`;
}

// A fenced break around a fullRow group, keyed "<index>|open" / "|close"
// (no item key has a "|" after the index)...
function groupBreak(index, side) {
    return { index: index, key: `${index}|${side}`, separator: "break", style: "", fence: true, cells: [1, 1], fullRow: false, items: "" };
}

// Item keys a source listed more than once (as strings, each once) —
// expand keeps only the first, so a duplicate is a source bug to report...
function duplicateKeys(items) {
    const seen = {};
    const twice = [];
    for (const it of items) {
        const key = `${it.key}`;
        if (seen[key] && twice.indexOf(key) === -1) twice.push(key);
        seen[key] = true;
    }
    return twice;
}

function keysOf(list) {
    return list.map(e => e.key);
}

function sameKeys(a, b) {
    return a.length === b.length && a.every((k, i) => k === b[i]);
}

// The steps that turn the slot list `oldKeys` into `newKeys`: remove the
// keys that are gone, then walk the new order moving kept keys into place
// and inserting new ones. A key in both is only ever moved, so its slot
// (and the view in it) survives...
function slotOps(oldKeys, newKeys) {
    const ops = [];
    const list = oldKeys.slice();
    for (let i = list.length - 1; i >= 0; i--) {
        if (newKeys.indexOf(list[i]) === -1) {
            ops.push({ op: "remove", at: i });
            list.splice(i, 1);
        }
    }
    newKeys.forEach((key, i) => {
        if (list[i] === key) return;
        const from = list.indexOf(key);
        if (from === -1) {
            ops.push({ op: "insert", at: i, key: key });
            list.splice(i, 0, key);
        } else {
            ops.push({ op: "move", from: from, to: i });
            list.splice(i, 0, list.splice(from, 1)[0]);
        }
    });
    return ops;
}

// ---- Self-check (run: node nino/Items.js) ----

function runSelfCheck() {
    const plain = (index) => ({ index: index, module: "m", view: "v", items: "" });
    const itemEntry = (index) => ({ index: index, module: "mango", view: "windowIcon", items: "WindowItems.qml" });
    const entries = [plain(1), itemEntry(2), null, plain(4)];
    const lists = { 2: [{ key: 7, data: { id: 7 } }, { key: 9, data: { id: 9 } }] };
    const entriesCopy = JSON.stringify(entries);
    const out = expand(entries, lists);
    assertEqual(keysOf(out), ["1", "2:7", "2:9", "4"], "expand: keys in order, nulls skipped");
    assertEqual([out[1].item, out[2].item, out[0].item], [{ id: 7 }, { id: 9 }, undefined], "expand: item data on item copies only");
    assertEqual(JSON.stringify(entries), entriesCopy, "expand: entries untouched");
    assertEqual(keysOf(expand(entries, { 2: [{ key: 7, data: 1 }, { key: 7, data: 2 }] })), ["1", "2:7", "4"], "expand: duplicate key, first kept");
    assertEqual(expand(entries, { 2: [{ key: 7, data: 1 }, { key: 7, data: 2 }] })[1].item, 1, "expand: first duplicate's data");
    assertEqual(keysOf(expand(entries, {})), ["1", "4"], "expand: no list → no items");
    // A fullRow item entry: one group owning its rows, fenced breaks around it...
    const groupEntries = [plain(1), Object.assign(itemEntry(2), { fullRow: true }), plain(4)];
    const grouped = expand(groupEntries, lists);
    assertEqual(keysOf(grouped), ["1", "2|open", "2:7", "2:9", "2|close", "4"], "fullRow group: breaks around");
    assertEqual([grouped[1].separator, grouped[1].fence, grouped[2].fullRow, grouped[3].fullRow], ["break", true, false, false],
        "fullRow group: fenced breaks, items not fullRow");
    assertEqual(keysOf(expand(groupEntries, {})), ["1", "4"], "fullRow group: no items, no breaks");
    // A source's separator that changes (same item key) gets a new grid key,
    // so the grid can't keep the old one...
    const asBreak = { index: 9, separator: "break", style: "", fence: true, cells: [1, 1], fullRow: false, items: "" };
    const asRow = Object.assign({}, asBreak, { separator: "row", style: "line" });
    assertEqual(keysOf(expand(entries, { 2: [{ key: "s", separator: asBreak }] }))[1] === keysOf(expand(entries, { 2: [{ key: "s", separator: asRow }] }))[1],
        false, "expand: changed separator, new key");
    // A separator among the items stands as itself, keyed like an item...
    const row = { index: 9, separator: "row", style: "line", fence: true, cells: [1, 1], fullRow: false, items: "" };
    const withSep = expand(entries, { 2: [{ key: 7, data: 1 }, { key: "s", separator: row }, { key: 9, data: 2 }] });
    assertEqual(keysOf(withSep), ["1", "2:7", "2:s~row/line/true", "2:9", "4"], "expand: separator keyed (its look in the key)");
    assertEqual([withSep[2].separator, withSep[2].index, withSep[2].item, withSep[2].module], ["row", 2, undefined, undefined],
        "expand: separator, not a copy of the item entry");

    // duplicateKeys: keys listed more than once (each named once)...
    assertEqual(duplicateKeys([{ key: 7 }, { key: 9 }, { key: 7 }, { key: 7 }]), ["7"], "duplicates named once");
    assertEqual(duplicateKeys([{ key: 7 }, { key: 9 }]), [], "no duplicates");
    assertEqual(sameKeys(["1", "2:7"], ["1", "2:7"]), true, "sameKeys equal");
    assertEqual(sameKeys(["1", "2:7"], ["1", "2:9"]), false, "sameKeys differ");

    // slotOps: applied in order to the old keys, they must give the new...
    const cases = [
        [["a", "b", "c"], ["a", "x", "b", "c"], "insert in the middle"],
        [["a", "b", "c"], ["a", "c"], "remove in the middle"],
        [["a", "b", "c"], ["a", "c", "b"], "swap two"],
        [[], ["a", "b"], "all new"],
        [["a", "b"], [], "all gone"],
        [["a", "b"], ["a", "b"], "same"],
        [["a", "b", "c", "d"], ["d", "x", "b"], "mixed"]
    ];
    for (const [before, after, label] of cases) {
        const ops = slotOps(before, after);
        assertEqual(applyOps(before, ops), after, `slotOps: ${label}`);
        // A key in both is moved, never removed and put back (its view stays)...
        const removed = ops.filter(o => o.op === "remove").map(o => applyUpTo(before, ops, o)[o.at]);
        assertEqual(removed.filter(k => after.indexOf(k) !== -1), [], `slotOps: ${label} keeps shared keys`);
    }
    assertEqual(slotOps(["a", "b"], ["a", "b"]), [], "slotOps: same → nothing");
    console.log("Items self-check passed");
}

// The keys after applying ops to a copy of `keys`...
function applyOps(keys, ops) {
    const list = keys.slice();
    for (const o of ops) applyOne(list, o);
    return list;
}

// The list just before op `stop` runs...
function applyUpTo(keys, ops, stop) {
    const list = keys.slice();
    for (const o of ops) {
        if (o === stop) return list;
        applyOne(list, o);
    }
    return list;
}

function applyOne(list, o) {
    if (o.op === "remove") list.splice(o.at, 1);
    else if (o.op === "insert") list.splice(o.at, 0, o.key);
    else list.splice(o.to, 0, list.splice(o.from, 1)[0]);
}

function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[Items self-check] ${label}: got ${a}, expected ${e}`);
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
