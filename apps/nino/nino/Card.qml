import QtQuick
import "../config"

// One tarot card as you see it: the background, the frame and its symbol,
// and a set of modules (ModuleHost). Its box (width, height, corners) is
// given by whoever holds it; `stateConfig` is the state's config block.
Rectangle {
    id: root

    // This state's config block: grid fields and frame (box fields unused here)...
    required property var stateConfig
    // The module services, handed on to the modules...
    property var moduleServices: null
    // Cell outlines on the modules' grid (development aid)...
    property bool debugGrid: false
    // Deck mode: which card of modules this one shows (0 = the first)...
    property int page: 0
    // Drawn solid: the background without its transparency (a deck drawn
    // as one picture adds the transparency back over all its cards)...
    property bool solid: false
    // Colours and font handed to views (and to context cards)...
    readonly property var theme: modules.theme
    // How many cards the modules make in this state (1 unless deck)...
    readonly property int pageCount: modules.pageCount
    // This state's card frame...
    readonly property var frame: stateConfig.frame
    // The bottom strip modules never enter: down to the frame line, plus
    // the half of the symbol that sits below it...
    readonly property real band: frame.bottomInset + frame.symbolSize / 2
    // The bottom line's middle, where the symbol centres. An empty card
    // closes the frame: the bottom sits at `inset` like the sides...
    readonly property real lineBottomInset: (modules.showsNothing ? frame.inset : frame.bottomInset) + frame.width / 2
    // Empty card: the symbol's box stays clear of the line by `inset`...
    readonly property real symbolPad: frame.inset + frame.width + frame.inset
    // That box's height, from the card — never from the Text's own height,
    // which follows its font size in the other layout (a binding loop)...
    readonly property real symbolBoxHeight: Math.max(0, height - 2 * symbolPad)

    // The box is the background colour; modules draw in foreground...
    color: solid ? opaque(ConfigLoader.data.background) : ConfigLoader.data.background
    // Modules never show outside the box — mid-grow, the box reveals them.
    // ponytail: square clip (lore.md L5); modulesPadding keeps cells off the
    // rounded corners at rest, but mid-morph a module may show in a corner
    // wedge. Upgrade to a MultiEffect mask if that's ever visible.
    clip: true

    // The frame line (no gap on an empty card): a gap the symbol's width
    // plus a quarter size each side. Declared before the modules, so it
    // sits under them...
    CardFrame {
        radius: root.radius
        lineWidth: root.frame.width
        color: ConfigLoader.data.accent
        inset: root.frame.inset
        bottomInset: modules.showsNothing ? root.frame.inset : root.frame.bottomInset
        gap: modules.showsNothing ? 0 : symbol.contentWidth + root.frame.symbolSize * 0.5
    }

    // The symbol: in the frame's bottom gap, centred on the line — or, on
    // an empty card, filling the middle (Qt shrinks it to fit its box)...
    Text {
        id: symbol
        readonly property bool fills: modules.showsNothing
        text: root.frame.symbol
        color: ConfigLoader.data.accent
        font.family: modules.font.family
        font.styleName: modules.font.styleName
        // Fit: pixelSize is the largest allowed, Qt picks the size that fits
        // width × height (down to minimumPixelSize)...
        fontSizeMode: fills ? Text.Fit : Text.FixedSize
        font.pixelSize: fills ? Math.max(1, root.symbolBoxHeight) : root.frame.symbolSize
        minimumPixelSize: 1
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        // An explicit box in both layouts — sizing it from the text's own
        // (implicit) size loops while Fit is on (lore.md L73). Gap layout: the card's
        // width and twice the symbol's size, the glyph centred inside...
        width: fills ? Math.max(0, root.width - 2 * root.symbolPad) : root.width
        height: fills ? root.symbolBoxHeight : root.frame.symbolSize * 2
        x: (root.width - width) / 2
        y: fills ? root.symbolPad : root.height - root.lineBottomInset - height / 2
    }

    // The modules, laid out for the size Nino is heading to (not the
    // mid-morph one), above the bottom band...
    ModuleHost {
        id: modules
        anchors.fill: parent
        anchors.bottomMargin: root.band
        targetWidth: root.stateConfig.width
        targetHeight: root.stateConfig.height - root.band
        cellWidth: root.stateConfig.cellWidth
        cellHeight: root.stateConfig.cellHeight
        cellGap: root.stateConfig.cellGap
        modulesPadding: root.stateConfig.modulesPadding
        gridAlignment: root.stateConfig.gridAlignment
        rowAlignment: root.stateConfig.rowAlignment
        overflow: root.stateConfig.overflow
        modules: root.stateConfig.modules
        fillAvailableSpace: root.stateConfig.fillAvailableSpace
        page: root.page
        moduleServices: root.moduleServices
        debugGrid: root.debugGrid
    }

    // A colour with its alpha set to full...
    function opaque(colour) {
        const c = Qt.color(colour);
        return Qt.rgba(c.r, c.g, c.b, 1);
    }

    // Scroll the modules by dy px (scroll overflow only)...
    function scrollBy(dy) {
        modules.scrollBy(dy);
    }

    // Hand a gesture at (x, y) on the card to the module there, if it
    // lists it, with the point in the view's own coordinates. True if a
    // module took it...
    function tapAt(gesture, x, y) {
        const view = moduleAt(x, y);
        if (view === null || view.taps.indexOf(gesture) === -1) return false;
        const p = view.item.mapFromItem(root, x, y);
        view.item.tap(gesture, p.x, p.y);
        return true;
    }

    // Would the module at (x, y) on the card take this gesture?
    function wantsTap(gesture, x, y) {
        const view = moduleAt(x, y);
        return view !== null && view.taps.indexOf(gesture) !== -1;
    }

    // A module's parsed module.json, or null — any module, listed here or not...
    function readManifest(name) {
        return modules.readManifest(name);
    }

    // The module under (x, y) on the card, if it has a context card:
    // { module, card }, else null...
    function cardAt(x, y) {
        const view = moduleAt(x, y);
        return view !== null && view.card !== null ? { module: view.module, card: view.card } : null;
    }

    // The module view under a point on the card, or null...
    function moduleAt(x, y) {
        const p = modules.mapFromItem(root, x, y);
        return modules.viewAt(p.x, p.y);
    }
}
