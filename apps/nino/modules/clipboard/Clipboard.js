// Clipboard history from cliphist: entries, filtering, row text and the
// command that copies one back. Pure functions, no QML.
// An entry is { id, kind, text, files }: kind "text", "files" or "image";
// text is cliphist's one-line preview (all whitespace already one space);
// files the file:// URIs of a "files" entry, else []; more: the preview
// was cut ("…") so the entry holds more files than `files` lists.

// `cliphist list` output → entries, newest first (cliphist's order). Each
// line is "<id>\t<preview>"; anything else is skipped...
function parseList(output) {
    return output.split("\n").map(entryOf).filter(e => e !== null);
}

// Does an entry match what's typed? Every word, any order, any case...
function matches(entry, query) {
    const text = rowText(entry).toLowerCase() + " " + entry.text.toLowerCase();
    return words(query).every(w => text.includes(w));
}

// What a list row shows: the text, the file's name ("3 files" for more,
// "3 folders" when `folders` says all are), or an image as
// "PNG 1916×1064 · 1 MiB"...
function rowText(entry, folders = []) {
    if (entry.kind === "files") return entry.files.length === 1 && !entry.more ? fileName(entry.files[0])
        : (entry.more ? Math.max(entry.files.length, 1) + "+" : entry.files.length) + (allFolders(entry, folders) ? " folders" : " files");
    if (entry.kind === "image") return imageLabel(entry.text);
    return entry.text;
}

// Which glyph a row gets: "text", "image", "folder" or "file" for one
// copied path, "folders" or "files" for several. `folders` lists the
// paths that are folders (only the disk knows; the service checks)...
function glyphKey(entry, folders) {
    if (entry.kind !== "files") return entry.kind;
    const several = entry.files.length > 1 || entry.more;
    if (allFolders(entry, folders)) return several ? "folders" : "folder";
    return several ? "files" : "file";
}

// The paths worth checking for folders: every path of every file entry
// whose list is whole (a cut one can't be known to be all folders)...
function checkPaths(entries) {
    // No flatMap in QML's JS engine: join the lists by hand...
    return entries.filter(e => e.kind === "files" && !e.more).reduce((all, e) => all.concat(e.files.map(pathOf)), []);
}

// Is every path of a whole file entry a folder?
function allFolders(entry, folders) {
    return !entry.more && entry.files.length > 0 && entry.files.every(f => folders.includes(pathOf(f)));
}

// The shell command that puts an entry back on the clipboard. Files go
// as a uri-list, so a file manager pastes the files, not their paths...
function copyCommand(entry) {
    const type = entry.kind === "files" ? " --type text/uri-list" : "";
    return "cliphist decode " + entry.id + " | wl-copy" + type;
}

// One `cliphist list` line → an entry, or null if it isn't one. The id
// must be all digits: it ends up in a shell command...
function entryOf(line) {
    const tab = line.indexOf("\t");
    const id = line.slice(0, tab);
    if (tab < 1 || !/^\d+$/.test(id)) return null;
    const text = line.slice(tab + 1);
    const kind = kindOf(text);
    return { id: id, kind: kind, text: text, files: kind === "files" ? wholeParts(text) : [], more: kind === "files" && isCut(text) };
}

// A preview's kind: cliphist marks binary data (images) with "[[ binary
// data"; files are file:// URIs and nothing else...
function kindOf(text) {
    if (/^\[\[ binary data .* \]\]$/.test(text)) return "image";
    const parts = wholeParts(text);
    // Cut before the first URI ended: a file list if that's how it starts...
    if (parts.length === 0) return isCut(text) && text.startsWith("file://") ? "files" : "text";
    return parts.every(p => /^file:\/\/\S+$/.test(p)) ? "files" : "text";
}

// A preview's space-separated parts, without the last one when cliphist
// cut the preview short (it ends in "…", mid-part)...
function wholeParts(text) {
    const parts = text.split(" ");
    if (isCut(text)) parts.pop();
    return parts;
}

// Did cliphist cut this preview short? It ends it with "…"...
function isCut(text) {
    return text.endsWith("…");
}

// "[[ binary data 1 MiB png 1916x1064 ]]" → "PNG 1916×1064 · 1 MiB";
// whatever parts are missing are left out...
function imageLabel(text) {
    const m = /^\[\[ binary data (\d+ \S+)(?: (\S+))?(?: (\d+)x(\d+))? \]\]$/.exec(text);
    if (!m) return "image";
    const format = m[2] ? m[2].toUpperCase() : "image";
    const size = m[3] ? " " + m[3] + "×" + m[4] : "";
    return format + size + " · " + m[1];
}

// A file:// URI → its path on disk, decoded ("file:///a%20b" → "/a b")...
function pathOf(uri) {
    const path = uri.replace(/^file:\/\/[^\/]*/, "");
    try { return decodeURIComponent(path); } catch (e) { return path; }
}

// A file:// URI's last part, decoded ("a%20b.txt" → "a b.txt")...
function fileName(uri) {
    const last = uri.replace(/\/+$/, "").split("/").pop();
    try { return decodeURIComponent(last); } catch (e) { return last; }
}

// What's typed → lowercase words, no empties...
function words(query) {
    return query.toLowerCase().split(/\s+/).filter(w => w.length > 0);
}

// Guarded: `module` doesn't exist in QML's JS engine (lore.md L39)...
if (typeof module !== "undefined") {
    module.exports = { parseList, matches, rowText, glyphKey, checkPaths, copyCommand, runSelfCheck };
}

// ---- Self-check (run: node modules/clipboard/Clipboard.js) ----

function runSelfCheck() {
    const list = parseList([
        "5\t[[ binary data 1 MiB png 1916x1064 ]]",
        "4\tfile:///home/a%20b.txt file:///home/c.png",
        "3\tfile:///home/only.pdf",
        "2\tline one line two",
        "x\tnot an entry",
        "",
        "1\t[[ binary data 3 KiB ]]"
    ].join("\n"));
    // Bad lines skipped, kinds told apart, newest first...
    assertEqual(list.map(e => e.id + e.kind), ["5image", "4files", "3files", "2text", "1image"], "parse + kinds");
    // Row text per kind...
    assertEqual(list.map(e => rowText(e)), ["PNG 1916×1064 · 1 MiB", "2 files", "only.pdf", "line one line two", "image · 3 KiB"], "row text");
    // Words in any order, any case; files match by name, images by label...
    assertEqual([matches(list[3], "TWO line"), matches(list[3], "three"), matches(list[2], "only"),
        matches(list[0], "png"), matches(list[3], "  ")], [true, false, true, true, true], "matches");
    // Copy commands; files as uri-list...
    assertEqual([copyCommand(list[3]), copyCommand(list[1])],
        ["cliphist decode 2 | wl-copy", "cliphist decode 4 | wl-copy --type text/uri-list"], "copy command");
    // Every path of whole file entries, decoded, for the folder check...
    assertEqual(checkPaths(list), ["/home/a b.txt", "/home/c.png", "/home/only.pdf"], "check paths");
    const folder = parseList("9\tfile:///home/my%20dir")[0];
    assertEqual([glyphKey(folder, ["/home/my dir"]), glyphKey(list[2], ["/home/my dir"]), glyphKey(list[1], []),
        glyphKey(list[0], []), glyphKey(list[3], [])], ["folder", "file", "files", "image", "text"], "glyph keys");
    // Several paths: folders only when every one is; files otherwise...
    const two = ["/home/a b.txt", "/home/c.png"];
    assertEqual([glyphKey(list[1], two), rowText(list[1], two), glyphKey(list[1], two.slice(1)), rowText(list[1], two.slice(1))],
        ["folders", "2 folders", "files", "2 files"], "several folders");
    // A cut preview: the partial last part dropped, "+" in the count...
    const cut = parseList("7\tfile:///a/x file:///a/y file:///a/z fi…\n6\tfile:///a/very-long-na…\n8\tsome text that got cu…")
    assertEqual(cut.map(e => e.kind + ":" + rowText(e) + ":" + glyphKey(e, [])),
        ["files:3+ files:files", "files:1+ files:files", "text:some text that got cu…:text"], "cut previews");
    assertEqual(checkPaths(cut), [], "cut entries not folder-checked");
    // A text that merely starts with file:// is text...
    assertEqual(kindOf("file:///a see this"), "text", "mixed text");
    console.log("Clipboard self-check passed");
}

// Throw-on-mismatch: console.assert never fails a run (lore.md L38)...
function assertEqual(actual, expected, label) {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) throw new Error(`[Clipboard self-check] ${label}: got ${a}, expected ${e}`);
}

// Only when run directly by node — `require` doesn't exist in QML...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
