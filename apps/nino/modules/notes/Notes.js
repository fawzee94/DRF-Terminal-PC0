// Notes as plain .txt files in one folder: reading the folder dump,
// titles, order, filtering, new names, the list after a save. Pure
// functions, no QML. A note is { path, modified, text }: modified in
// seconds since 1970 (the file's mtime), text the whole file.

// The folder dump → notes, last edited first. The service prints each
// file as "<mtime>\0<path>\0<text>\0" (a NUL never occurs in a text
// note); anything incomplete is skipped...
function parseDump(dump) {
    const parts = dump.split("\0");
    const notes = [];
    for (let i = 0; i + 2 < parts.length; i += 3) {
        const modified = Number(parts[i]);
        if (parts[i + 1] !== "" && !isNaN(modified)) notes.push({ path: parts[i + 1], modified: modified, text: parts[i + 2] });
    }
    return newestFirst(notes);
}

// A note's title: its first line with something on it, or "(empty)"...
function titleOf(note) {
    const line = note.text.split("\n").find(l => l.trim() !== "");
    return line === undefined ? "(empty)" : line.trim();
}

// Does a note match what's typed? Every word, any order, any case, in
// its title or its text...
function matches(note, query) {
    const text = note.text.toLowerCase();
    return words(query).every(w => text.includes(w));
}

// A file name for a note made at `date`: "2026-12-02_1530.txt"; taken,
// with seconds; still taken, with "-2", "-3"... `taken` lists the
// folder's file names...
function newName(date, taken) {
    const day = `${date.getFullYear()}-${two(date.getMonth() + 1)}-${two(date.getDate())}`;
    const minute = `${day}_${two(date.getHours())}${two(date.getMinutes())}`;
    const second = `${minute}${two(date.getSeconds())}`;
    if (!taken.includes(`${minute}.txt`)) return `${minute}.txt`;
    if (!taken.includes(`${second}.txt`)) return `${second}.txt`;
    let n = 2;
    while (taken.includes(`${second}-${n}.txt`)) n++;
    return `${second}-${n}.txt`;
}

// The list after a note was saved: that note with its new text and time,
// added if it's new, then last edited first. A new list; `notes` is
// left as it was...
function withSaved(notes, path, text, modified) {
    const others = notes.filter(n => n.path !== path);
    return newestFirst(others.concat([{ path: path, modified: modified, text: text }]));
}

// The list without a deleted note (a new list)...
function withoutNote(notes, path) {
    return notes.filter(n => n.path !== path);
}

// "~/x" → "<home>/x"; anything else as it is...
function expandHome(folder, home) {
    if (folder === "~") return home;
    return folder.startsWith("~/") ? home + folder.slice(1) : folder;
}

// A path's last part ("/a/b/c.txt" → "c.txt")...
function fileName(path) {
    return path.split("/").pop();
}

// A copy sorted by last edit, newest first...
function newestFirst(notes) {
    return notes.slice().sort((a, b) => b.modified - a.modified);
}

// What's typed → lowercase words, no empties...
function words(query) {
    return query.toLowerCase().split(/\s+/).filter(w => w.length > 0);
}

// A number as two digits ("5" → "05")...
function two(n) {
    return String(n).padStart(2, "0");
}

// Guarded: `module` doesn't exist in QML's JS engine (lore.md L39)...
if (typeof module !== "undefined") {
    module.exports = { parseDump, titleOf, matches, newName, withSaved, withoutNote, expandHome, fileName, runSelfCheck };
}

// ---- Self-check (run: node modules/notes/Notes.js) ----

function runSelfCheck() {
    // The dump: three per note, newest first, a broken tail skipped...
    // (joined with NUL: "\0" before a digit would be an octal escape)...
    const notes = parseDump(["100", "/n/a.txt", "Shopping\nmilk", "300", "/n/b.txt", "\n\n  Ideas  \nfoo bar",
        "200", "/n/c.txt", "", "bad", "/n/x"].join("\u0000"));
    assertEqual(notes.map(n => n.path), ["/n/b.txt", "/n/c.txt", "/n/a.txt"], "parse + order");
    // Titles: first line with text, trimmed; nothing → "(empty)"...
    assertEqual(notes.map(titleOf), ["Ideas", "(empty)", "Shopping"], "titles");
    // Filter: words in any order, any case, title or text...
    assertEqual([matches(notes[0], "BAR ideas"), matches(notes[2], "milk shop"), matches(notes[2], "eggs"), matches(notes[1], " ")],
        [true, true, false, true], "matches");
    // New names: by minute, then second, then a counter...
    const d = new Date(2026, 11, 2, 15, 30, 7);
    assertEqual([newName(d, []), newName(d, ["2026-12-02_1530.txt"]),
        newName(d, ["2026-12-02_1530.txt", "2026-12-02_153007.txt", "2026-12-02_153007-2.txt"])],
        ["2026-12-02_1530.txt", "2026-12-02_153007.txt", "2026-12-02_153007-3.txt"], "new names");
    // After a save: replaced or added, re-sorted, the old list untouched...
    const saved = withSaved(notes, "/n/a.txt", "Shopping\nmilk eggs", 400);
    assertEqual([saved.map(n => n.path), saved[0].text, notes[2].text],
        [["/n/a.txt", "/n/b.txt", "/n/c.txt"], "Shopping\nmilk eggs", "Shopping\nmilk"], "with saved");
    assertEqual(withSaved(notes, "/n/new.txt", "hi", 500)[0].path, "/n/new.txt", "with saved new");
    assertEqual(withoutNote(notes, "/n/c.txt").map(n => n.path), ["/n/b.txt", "/n/a.txt"], "without note");
    // ~ expands; other paths stay; a path's file name...
    assertEqual([expandHome("~/Documents/NinoNotes", "/home/u"), expandHome("~", "/home/u"), expandHome("/srv/n", "/home/u"), fileName("/n/a.txt")],
        ["/home/u/Documents/NinoNotes", "/home/u", "/srv/n", "a.txt"], "home + file name");
    console.log("Notes self-check passed");
}

// Throw-on-mismatch: console.assert never fails a run (lore.md L38)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[Notes self-check] ${label}: got ${a}, expected ${e}`);
}

// Only when run directly by node — `require` doesn't exist in QML...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
