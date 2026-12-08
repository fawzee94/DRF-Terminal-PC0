import QtQuick

// Which of a set of same-layer windows is on top, so a press raises only a
// window that may be covered. Layer-shell has no stacking order to ask
// for, so it's tracked: the last window opened or raised. Reusable: the
// windows are handed in (anything with a raise()).
QtObject {
    // The window believed on top, or null (unknown)...
    property var top: null

    // A window just opened: new windows draw above the rest...
    function opened(window) {
        top = window;
    }

    // Bring `window` up, unless it's already on top...
    function raise(window) {
        if (top === window) return;
        top = window;
        window.raise();
    }

    // Something else came on top (a full-screen window): nobody's known
    // to be on top now...
    function forget() {
        top = null;
    }
}
