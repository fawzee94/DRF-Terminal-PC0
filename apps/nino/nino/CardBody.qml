import QtQuick
import Quickshell
import "../config"
import "Modules.js" as Modules

// What a context card looks like: Nino's tarot look (background, accent
// frame line) at the module's fixed size, the module's card view above
// the bottom band, and the buttons in the frame's bottom gap — the
// module's own (e.g. + new), then ● follow / park, ▼ close. A keyboard card's view gets the keys; Esc or the view's
// done() asks to close. Cues scale, fade and squish it like Nino's body.
Item {
    id: root

    // The module, its card view's file (in the module's folder), and the
    // colours and font views get...
    required property string module
    required property string file
    required property var theme
    // What this card uses ({ module, uses, services }) and the module
    // services handing them out...
    property var user: ({ module: "", uses: [], services: {} })
    property var moduleServices: null
    // Following the cursor (● accent) or parked (● foreground, "toggled")...
    property bool following: false
    // Keyboard: the keys go to the view, Esc closes...
    property bool keyboard: false
    // What the module handed this card when it opened it (null: the
    // module's own card) — the view gets it as `args`...
    property var args: null
    // The card's height (px), or with fitHeight the most it grows to: it
    // is then as tall as its view wants (implicitHeight) plus the frame.
    // A view taller than that scrolls itself...
    property real maxHeight: 0
    property bool fitHeight: false
    readonly property real fittedHeight: view.item ? view.item.implicitHeight + band + pad + frame.inset : maxHeight
    height: fitHeight ? Math.min(maxHeight, fittedHeight) : maxHeight
    // The module's own buttons, before ● ▼: [{ name, glyph }]...
    property var ownButtons: []
    // Draw ● follow and ▼ close (a popup doesn't)...
    property bool frameButtons: true
    // A popup (a menu): its view gets keys through `key(event)`, never
    // focus. The first popup of a chain holds the keyboard and hands each
    // key to `keyTarget` — the newest popup of its chain (null: itself)...
    property bool popup: false
    property var keyTarget: null
    // The look shared by every card (config contextCards)...
    readonly property var look: ConfigLoader.data.contextCards
    readonly property var frame: look.frame
    // The corner radius; Cues bind each corner while squishing...
    readonly property real radius: look.radius
    property real topLeftRadius: radius
    property real topRightRadius: radius
    property real bottomLeftRadius: radius
    property real bottomRightRadius: radius
    // The bottom strip the view never enters: down to the line, plus the
    // half of the buttons that sits below it...
    readonly property real band: frame.bottomInset + frame.buttonSize / 2
    // The view stays clear of the line by `inset`...
    readonly property real pad: frame.inset + frame.width + frame.inset
    // The bottom line's middle, where the buttons centre...
    readonly property real lineY: height - frame.bottomInset - frame.width / 2

    // Esc, or the view's done(): whoever holds the card closes it...
    signal closeRequested()
    // The view asked for another of its module's cards (openCard)...
    signal openCardRequested(string kind, string id, var args)
    // A popup's view asked to close its whole chain (a menu entry picked)...
    signal closeChainRequested()

    // A keyboard card has the keyboard: the view gets it first, Esc that it
    // doesn't take comes up here (keys travel up to the parent)...
    focus: keyboard
    // (a popup's Esc goes on to onPressed below — Qt calls the key's own
    // handler first, then onPressed if that one left it)...
    Keys.onEscapePressed: (event) => {
        if (keyboard && !popup) closeRequested();
        else event.accepted = false;
    }
    // A popup gets every key here (its view never has focus): the newest
    // popup of the chain gets it first...
    Keys.onPressed: (event) => { if (popup) (keyTarget || root).popupKey(event); }

    // The card itself: background, rounded like Nino...
    Rectangle {
        anchors.fill: parent
        color: ConfigLoader.data.background
        radius: root.radius
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
    }

    // The frame line, with a gap the buttons' width plus a quarter size
    // each side...
    CardFrame {
        radius: root.radius
        lineWidth: root.frame.width
        color: ConfigLoader.data.accent
        inset: root.frame.inset
        bottomInset: root.frame.bottomInset
        // No buttons at all: a closed frame...
        gap: buttons.width > 0 ? buttons.width + root.frame.buttonSize / 2 : 0
    }

    // The module's card view, handed the theme, inside the frame...
    Loader {
        id: view
        x: root.pad
        y: root.pad
        width: root.width - 2 * root.pad
        height: root.height - root.band - root.pad - root.frame.inset
        clip: true
        // So a view's own focused item (a text field) gets the keys — not
        // a popup's, whose keys come through key(event)...
        focus: !root.popup
        onStatusChanged: root.checkLoaded()
        // Loaded with its contract set: a view's `required` properties must
        // be given at creation, a plain `source` leaves them unset...
        Component.onCompleted: setSource("file://" + Quickshell.shellPath(`modules/${root.module}/${root.file}`), root.contractValues())
    }
    Binding { target: view.item; property: "theme"; value: root.theme; when: view.item !== null }
    // A card listing "uses" gets its services, kept current...
    Binding { target: view.item; property: "services"; value: root.servicesOf(); when: view.item !== null && root.user.uses.length > 0 }
    // A view may ask to be closed (a launcher, after launching)...
    Connections {
        target: view.item
        ignoreUnknownSignals: true
        function onDone() { root.closeRequested(); }
        function onOpenCard(kind, id, args) { root.openCardRequested(kind, id, args); }
        function onCloseAll() { root.closeChainRequested(); }
    }

    // The module's buttons, ● follow/park, ▼ close, centred on the bottom line...
    Row {
        id: buttons
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.lineY - height / 2
        spacing: root.frame.buttonSize / 2
        Repeater {
            id: own
            model: root.ownButtons
            Text {
                required property var modelData
                text: modelData.glyph
                color: ConfigLoader.data.foreground
                font.family: root.theme.font.family
                font.styleName: root.theme.font.styleName
                font.pixelSize: root.frame.buttonSize
            }
        }
        Text {
            id: follow
            visible: root.frameButtons
            text: "●"
            color: root.following ? ConfigLoader.data.accent : ConfigLoader.data.foreground
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            font.pixelSize: root.frame.buttonSize
        }
        Text {
            id: close
            visible: root.frameButtons
            text: "▼"
            color: ConfigLoader.data.accent
            font.family: root.theme.font.family
            font.styleName: root.theme.font.styleName
            font.pixelSize: root.frame.buttonSize
        }
    }

    // Which button is at (x, y) on the card: "follow", "close", one of the
    // module's own names, or ""...
    function buttonAt(x, y) {
        if (hits(follow, x, y)) return "follow";
        if (hits(close, x, y)) return "close";
        for (let i = 0; i < own.count; i++) {
            if (hits(own.itemAt(i), x, y)) return ownButtons[i].name;
        }
        return "";
    }

    // A click at (x, y) on the card, off the buttons: the view gets it as
    // `tap(gesture, x, y)` in its own coordinates, if it declares one and
    // the click landed on it...
    function tapAt(gesture, x, y) {
        if (!view.item || typeof view.item.tap !== "function") return;
        const p = view.mapFromItem(root, x, y);
        if (p.x >= 0 && p.y >= 0 && p.x < view.width && p.y < view.height) view.item.tap(gesture, p.x, p.y);
    }

    // A key for this popup: its view's `key(event)` takes it (returns
    // true), else Esc closes this popup...
    function popupKey(event) {
        event.accepted = true;
        if (view.item && typeof view.item.key === "function" && view.item.key(event)) return;
        if (event.key === Qt.Key_Escape) closeRequested();
        else event.accepted = false;
    }

    // One of the module's buttons was clicked: tell the view, if it listens
    // (`function button(name)`)...
    function press(name) {
        if (view.item && typeof view.item.button === "function") view.item.button(name);
    }

    // After the view loads: name the card if it failed, or if it forgot
    // the contract (theme)...
    function checkLoaded() {
        if (view.status === Loader.Error) console.warn(`[CardBody] ${module}/${file}: failed to load`);
        if (view.status !== Loader.Ready) return;
        const wanted = ["theme"].concat(user.uses.length > 0 ? ["services"] : [], args !== null ? ["args"] : []);
        const missing = Modules.missingContract(view.item, wanted);
        if (missing.length > 0) console.warn(`[CardBody] ${module}/${file} does not declare: ${missing.join(", ")}`);
    }

    // The view's starting contract: the theme, its services if it uses
    // any, its args if it was opened with some...
    function contractValues() {
        const values = { theme: theme };
        if (user.uses.length > 0) values.services = servicesOf();
        if (args !== null) values.args = args;
        return values;
    }

    // What the card view is handed for its "uses" — re-read whenever a
    // service starts or stops (the revision)...
    function servicesOf() {
        if (moduleServices === null) return {};
        return moduleServices.revision >= 0 ? moduleServices.servicesFor(user) : {};
    }

    // Is (x, y) on the card inside this item's box?
    function hits(item, x, y) {
        const p = item.mapFromItem(root, x, y);
        // A hidden button (no ● ▼) can't be clicked...
        return item.visible && p.x >= 0 && p.y >= 0 && p.x < item.width && p.y < item.height;
    }
}
