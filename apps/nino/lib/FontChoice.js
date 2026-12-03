// Font choice: is the configured font a system font name or a font file?
// A value starting with "/" or "~/" is a file path; anything else is a
// family name. Pure functions. Reusable: no QML, no project config — the
// home folder is handed in.

// The configured font → a file URL to load, or "" when it is a family name
// (or empty, meaning the default font)...
function fileUrl(value, home) {
    if (value.startsWith("/")) return "file://" + value;
    if (value.startsWith("~/")) return "file://" + home + value.slice(1);
    return "";
}

// ---- Self-check (run: node lib/FontChoice.js) ----

function runSelfCheck() {
    assertEqual(fileUrl("JetBrains Mono", "/home/a"), "", "family name");
    assertEqual(fileUrl("", "/home/a"), "", "empty = default");
    assertEqual(fileUrl("/usr/share/fonts/X.ttf", "/home/a"), "file:///usr/share/fonts/X.ttf", "absolute");
    assertEqual(fileUrl("~/fonts/X.otf", "/home/a"), "file:///home/a/fonts/X.otf", "home");
    assertEqual(fileUrl("~/My Fonts/X.ttf", "/home/a"), "file:///home/a/My Fonts/X.ttf", "spaces kept");
    assertEqual(fileUrl("~", "/home/a"), "", "bare tilde is a name");
    assertEqual(fileUrl("~foo", "/home/a"), "", "tilde-word is a name");
    assertEqual(fileUrl(" /x.ttf", "/home/a"), "", "not trimmed");
    console.log("FontChoice self-check passed");
}

function assertEqual(actual, expected, label) {
    if (actual !== expected) throw new Error(`[FontChoice self-check] ${label}: got ${JSON.stringify(actual)}, expected ${JSON.stringify(expected)}`);
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
