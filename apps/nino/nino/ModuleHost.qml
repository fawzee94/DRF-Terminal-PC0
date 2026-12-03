import QtQuick
import QtQuick.Effects
import QtQuick.Window
import Quickshell
import Quickshell.Io
import "../config"
import "../lib/ConfigTools.js" as ConfigTools
import "../lib/FontChoice.js" as FontChoice
import "../lib/GridPack.js" as GridPack
import "Items.js" as Items
import "Modules.js" as Modules

// Nino's content: the state's module list on a grid of fixed-size cells,
// as many as the box's target size fits. Knows modules only through
// config: reads each one's modules/<name>/module.json, packs, and keeps one
// Loader per grid entry that hands its view the module contract. An item
// view's entry becomes one grid entry per item its module's source lists.
Item {
    id: root

    // The size the box is heading to — the layout never follows a morph mid-way...
    property real targetWidth
    property real targetHeight
    // This state's grid: a cell's width and height (px), px between cells, px kept clear inside the edge...
    property real cellWidth
    property real cellHeight
    property real cellGap
    property real modulesPadding
    // Where the grid sits in the box ({ horizontal, vertical }), and where a
    // module alone in its rows sits along them...
    property var gridAlignment
    property string rowAlignment
    // This state's module list (config entries) and whether later modules
    // may go back into gaps left earlier...
    property var modules: []
    property bool fillAvailableSpace: true
    // Too many modules to fit: "none" (show what fits), "scroll" or "deck"...
    property string overflow: "none"
    // Scroll mode: how far the modules are scrolled up (px). scrollTarget is
    // where the wheel sent them; scrollY eases after it...
    property real scrollTarget: 0
    property real scrollY: 0
    Behavior on scrollY { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
    // Deck mode: which card is shown (0 = the first)...
    property int page: 0
    // Cell outlines over the modules (development aid; handed in)...
    property bool debugGrid: false
    // The module services (handed in), and this host's id with them ("" until set)...
    property var moduleServices: null
    property string servicesOwner: ""

    // Config, shortened...
    readonly property var cfg: ConfigLoader.data
    // One resolved entry per config entry (null = skipped), list order kept.
    // Each load (startup, reloadConfig) re-reads the module files right
    // here, so entries never meet another load's files...
    readonly property var entries: resolveAll(modules, readManifests(modules))
    // The entries whose view is an item view (each gets an item source)...
    readonly property var itemEntries: entries.filter(e => e !== null && e.items !== "")
    // Each item entry's latest list from its source ({ <entry index>: [{ key, data }] })...
    property var itemLists: ({})
    // Item-source warnings already given ("<entry index>:<message>")...
    property var itemWarnings: ({})
    // Resolved separators from item sources, by entry and value (itemSeparator)...
    property var separatorCache: ({})
    // What gets packed: the plain entries, and one per item (Items.js).
    // Reassigned only when its keys change — a window retitle leaves it
    // alone, so nothing re-packs and no view reloads...
    property var expanded: []
    // The latest item data by key (follows every item update)...
    property var itemByKey: ({})
    // Key → position in `expanded`...
    readonly property var keyIndex: indexOfKeys(expanded)
    // True while a re-pack comes only from items coming and going: the
    // scroll and the deck page stay where they are...
    property bool itemsOnly: false
    readonly property bool scrolls: overflow === "scroll"
    readonly property bool decks: overflow === "deck"
    // How many cells fit, where the grid sits, which cell each entry takes.
    // Scroll packs on a grid tall enough for everything, from the top...
    readonly property var grid: GridPack.gridSize(targetWidth, targetHeight, cellWidth, cellHeight, cellGap, modulesPadding)
    readonly property var packGrid: scrolls ? GridPack.tallGrid(grid, expanded) : grid
    readonly property var fitOrigin: GridPack.gridOrigin(targetWidth, targetHeight, grid, cellWidth, cellHeight, cellGap, modulesPadding, gridAlignment)
    readonly property var origin: scrolls ? { x: fitOrigin.x, y: modulesPadding } : fitOrigin
    // Every card's placements, in `expanded` order: deck splits the modules
    // over as many cards as it takes; otherwise there's one...
    readonly property var cards: decks
        ? GridPack.pages(grid, expanded, fillAvailableSpace, rowAlignment)
        : [GridPack.pack(packGrid, expanded, fillAvailableSpace, rowAlignment)]
    readonly property int pageCount: cards.length
    // The card shown (a page past the end — fewer cards now — shows the
    // last). cards.length, not pageCount: a neighbour binding can lag a
    // moment behind (lore.md L46), and the index must fit this very list...
    readonly property var placements: cards[Math.max(0, Math.min(page, cards.length - 1))]
    // Rows the modules reach down to, and how far they can scroll (0 = all fit)...
    readonly property int usedRows: GridPack.usedRows(placements)
    readonly property real maxScroll: scrolls ? Math.max(0, 2 * modulesPadding + (usedRows > 0 ? boxPx(usedRows, cellHeight) : 0) - targetHeight) : 0
    // No module shows at this size: the list is empty or none fits...
    readonly property bool showsNothing: placements.every(p => p === null)
    // The font file to load ("" when config names a system font)...
    readonly property string fontUrl: FontChoice.fileUrl(cfg.font, Quickshell.env("HOME"))
    // The font views use: config's family name, or the loaded file's family
    // and style — the style keeps a file's weight, e.g. "ExtraLight" ("" = default)...
    readonly property var font: fontUrl === "" ? { family: cfg.font, styleName: "" }
        : fontFile.object && fontFile.object.status === FontLoader.Ready ? { family: fontFile.object.name, styleName: fontFile.object.font.styleName }
        : { family: "", styleName: "" }
    // The colours, font and text-scroll timing every view is handed...
    readonly property var theme: ({ background: cfg.background, foreground: cfg.foreground, accent: cfg.accent, font: font, textScroll: cfg.animations.textScroll })

    // A module.json is opened just long enough for one read...
    Component {
        id: manifestFile
        // Quiet: a missing module is reported once, by Modules.js...
        FileView { blockLoading: true; printErrors: false }
    }

    // A FontLoader only while config names a file — an empty source makes
    // Qt warn. A bad path: Qt warns with the path, views get the default font...
    Instantiator {
        id: fontFile
        model: root.fontUrl === "" ? 0 : 1
        delegate: FontLoader { source: root.fontUrl }
    }

    // One item source per item entry (the module's QML file), handed the
    // entry's options and services; its `items` list comes back here. Made
    // while this state is shown, placed or not...
    Instantiator {
        model: root.itemEntries
        delegate: Loader {
            id: source
            required property var modelData
            readonly property var entry: modelData

            Component.onCompleted: setSource(root.sourcePath(entry), { options: entry.options, services: root.servicesOf(entry) })
            onStatusChanged: {
                if (status === Loader.Error) console.warn(`[ModuleHost] ${root.sourcePath(entry)}: failed to load`);
                if (status !== Loader.Ready) return;
                const missing = Modules.missingContract(item, ["options", "services", "items"]);
                if (missing.length > 0) console.warn(`[ModuleHost] ${entry.module}/${entry.items} does not declare: ${missing.join(", ")}`);
                root.takeItems(entry.index, item.items);
            }
            // Keep its options and services live...
            Binding { target: source.item; property: "options"; value: source.entry.options; when: source.item !== null }
            Binding { target: source.item; property: "services"; value: root.servicesOf(source.entry); when: source.item !== null }
            // Each new list: to the host...
            Connections {
                target: source.item
                ignoreUnknownSignals: true
                function onItemsChanged() { root.takeItems(source.entry.index, source.item.items); }
            }
        }
    }

    // The modules' window. Scrolling: clipped, and drawn through a mask
    // that fades the edges where modules are hidden. Otherwise no mask,
    // no clip — modules may cross the frame...
    Item {
        id: viewport
        anchors.fill: parent
        clip: root.maxScroll > 0
        // A layer only on scroll sizes: a layer is a picture of the modules,
        // which softens thin lines; other sizes draw them directly...
        layer.enabled: root.scrolls
        // Drawn at twice the screen's resolution: a picture at 1:1 blurs when
        // it lands between pixels or is zoomed (drag hold); at 2× it stays sharper...
        layer.textureSize: Qt.size(Math.ceil(width * 2 * Screen.devicePixelRatio), Math.ceil(height * 2 * Screen.devicePixelRatio))
        // The effect is handed in again each time the layer turns on: set
        // once, a layer switched on later never showed it (lore.md L72)...
        layer.effect: root.scrolls ? fadeEffect : null

        // The mask's alpha becomes the modules' alpha. Threshold 0.5 with
        // spread 1 makes the soft edge run from 0 to 1, passing the gradient
        // straight through (threshold 0 puts it below 0: all opaque; lore.md L71)...
        Component {
            id: fadeEffect
            MultiEffect {
                maskEnabled: root.maxScroll > 0
                maskSource: fadeMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
        }

        // Everything that scrolls, moved up by scrollY...
        Item {
            id: content
            width: parent.width
            height: parent.height
            y: -root.scrollY

            // Development aid (debugGrid): an outline on every grid cell,
            // drawn over the modules. Off = no cells at all...
            Repeater {
                model: root.debugGrid ? root.grid.columns * Math.max(root.grid.rows, root.usedRows) : 0
                delegate: Rectangle {
                    required property int index
                    z: 1
                    x: root.origin.x + (index % root.grid.columns) * (root.cellWidth + root.cellGap)
                    y: root.origin.y + Math.floor(index / root.grid.columns) * (root.cellHeight + root.cellGap)
                    width: root.cellWidth
                    height: root.cellHeight
                    color: "transparent"
                    // Magenta, mostly see-through (alpha first: 0x59 ≈ 35 %)...
                    border.color: "#59ff00ff"
                    border.width: 1
                }
            }

            // One slot per grid entry, by key: only a key that comes or goes
            // adds or removes a slot, so every other slot (and its view)
            // stays alive. A plain count model would rebuild them all
            // whenever it changes (lore.md L84)...
            ListModel { id: slotModel }
            Repeater {
                id: slots
                model: slotModel

                delegate: Loader {
                    id: slot

                    // This slot's key, and where it is in `expanded` now...
                    required property string key
                    readonly property int at: root.keyIndex.hasOwnProperty(key) ? root.keyIndex[key] : -1
                    readonly property var entry: at >= 0 ? root.expanded[at] : null
                    readonly property var placement: at >= 0 ? root.placements[at] : null
                    // A separator: drawn by Nino, no contract, clicks or services...
                    readonly property bool isSeparator: entry !== null && !!entry.separator
                    // Which view file is loaded now ("" = none), to know when to swap...
                    property string loadedPath: ""

                    // Its cell in pixels...
                    x: placement ? root.origin.x + placement.col * (root.cellWidth + root.cellGap) : 0
                    y: placement ? root.origin.y + placement.row * (root.cellHeight + root.cellGap) : 0
                    width: placement ? root.boxPx(placement.cells[0], root.cellWidth) : 0
                    height: placement ? root.boxPx(placement.cells[1], root.cellHeight) : 0

                    // Later, not now: mid-update a slot can read its new
                    // position against the old placements and look unplaced,
                    // which would unload a view that stays. Its own timer,
                    // not Qt.callLater: a removed slot must take its pending
                    // sync with it, or the call lands on a deleted Loader
                    // and crashes Quickshell (lore.md L85)...
                    onPlacementChanged: settle.restart()
                    onEntryChanged: settle.restart()
                    Timer { id: settle; interval: 0; onTriggered: slot.sync() }
                    Component.onCompleted: sync()
                    onStatusChanged: root.checkLoaded(slot)

                    // The loaded view is this entry's (a state switch can hand
                    // the slot another module's entry a moment before the
                    // view swaps — its values must not land on the old view)...
                    readonly property bool matches: slot.item !== null && entry !== null && status === Loader.Ready && loadedPath === root.viewPath(entry)

                    // Keep the view's contract values live once it exists.
                    // Delayed: on a state switch the value can update before
                    // `matches` does, so write only once both settled (lore.md L89)...
                    Binding { target: slot.item; property: "cells"; value: slot.placement ? slot.placement.cells : [1, 1]; when: slot.matches && !slot.isSeparator && slot.placement !== null; delayed: true }
                    Binding { target: slot.item; property: "options"; value: slot.entry ? slot.entry.options : ({}); when: slot.matches && !slot.isSeparator; delayed: true }
                    Binding { target: slot.item; property: "theme"; value: root.theme; when: slot.item !== null }
                    // A separator gets its entry (a reload may change its style)...
                    Binding { target: slot.item; property: "entry"; value: slot.entry; when: slot.matches && slot.isSeparator; delayed: true }
                    // A view listing "uses" gets its services, kept current...
                    Binding {
                        target: slot.item
                        property: "services"
                        value: root.servicesOf(slot.entry)
                        when: slot.matches && !slot.isSeparator && slot.entry.uses.length > 0
                        delayed: true
                    }
                    // An item view gets its item, kept current (a retitle lands here)...
                    Binding {
                        target: slot.item
                        property: "item"
                        value: root.itemByKey[slot.key]
                        when: slot.matches && !slot.isSeparator && slot.entry.items !== "" && root.itemByKey.hasOwnProperty(slot.key)
                        delayed: true
                    }

                    // Load, swap or unload the view — never reload one that stays
                    // placed with the same file (a size change keeps its state)...
                    function sync() {
                        // A change handler can run before its neighbour binding
                        // catches up (lore.md L46), so both must be there...
                        const path = placement && entry ? root.viewPath(entry) : "";
                        if (path === loadedPath) return;
                        // Set imperatively, never a source binding (lore.md L59).
                        // loadedPath after the swap: set before, `matches` would
                        // call the old view this entry's for a moment...
                        setSource(path, path === "" ? {} : root.contractValues(entry, placement, key));
                        loadedPath = path;
                    }
                }
            }
        }
    }

    // The fade: opaque, going clear over half a cell at an edge with
    // hidden modules past it. Only drawn into the mask, never shown...
    Item {
        id: fadeMask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        // Half a cell as a share of the height (at most half of it)...
        readonly property real fade: height > 0 ? Math.min(0.5, root.cellHeight / 2 / height) : 0
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: root.scrollY > 0.5 ? "transparent" : "black" }
                GradientStop { position: fadeMask.fade; color: "black" }
                GradientStop { position: 1 - fadeMask.fade; color: "black" }
                GradientStop { position: 1; color: root.scrollY < root.maxScroll - 0.5 ? "transparent" : "black" }
            }
        }
    }

    // A new layout (size change, reload) starts at the top; items coming
    // and going keep the scroll where it is (pulled back in range)...
    onPlacementsChanged: scrollTo(itemsOnly ? scrollTarget : 0)
    // A reload (new entries): rebuild the grid entries...
    onEntriesChanged: refreshItems(false)
    Component.onCompleted: refreshItems(false)
    onCardsChanged: shareServices()
    // Item sources need their services even before they list anything; on a
    // state switch `cards` can change before `itemEntries` catches up
    // (lore.md L46), so share again once it has...
    onItemEntriesChanged: shareServices()
    onModuleServicesChanged: {
        if (moduleServices !== null && servicesOwner === "") servicesOwner = moduleServices.newOwner();
        shareServices();
    }
    // Gone (a state change, a deck page closing): its views use nothing now...
    Component.onDestruction: if (moduleServices !== null && servicesOwner !== "") moduleServices.setUsers(servicesOwner, [])
    onMaxScrollChanged: scrollTo(scrollTarget)

    // One resolved entry per config entry, null where it can't be shown...
    // (a module or a separator)...
    function resolveAll(list, manifests) {
        const schemas = { moduleEntry: ConfigLoader.schema.moduleEntry, separatorEntry: ConfigLoader.schema.separatorEntry };
        return list.map((raw, i) => Modules.resolveAny(raw, i, manifestFor(raw, manifests), schemas, ConfigTools));
    }

    // An item source's new list for entry `index`. Not a list → none (one
    // bad source mustn't stop every module's update); keys listed twice →
    // only the first shows, warned once per new set...
    function takeItems(index, list) {
        const listed = Array.isArray(list) ? list : [];
        if (!Array.isArray(list) && list !== undefined) warnItems(index, "items is not a list");
        // A separator among the items is resolved like a config one; a bad one is left out...
        const items = listed.map(it => (it && it.separator !== undefined ? Object.assign({}, it, { separator: itemSeparator(index, it.separator) }) : it))
            .filter(it => !(it && it.separator === null));
        const twice = Items.duplicateKeys(items);
        if (twice.length > 0) warnItems(index, `items lists keys more than once (${twice.join(", ")}); the first of each shows`);
        const next = Object.assign({}, itemLists);
        next[index] = items;
        itemLists = next;
        refreshItems(true);
    }

    // A source's separator → resolved (or null, warned). Kept per value: a
    // source lists the same one on every update, and it warns only once...
    function itemSeparator(index, raw) {
        const id = `${index}:${JSON.stringify(raw)}`;
        if (!separatorCache.hasOwnProperty(id)) {
            separatorCache[id] = Modules.resolveSeparator(raw, index - 1, ConfigLoader.schema.separatorEntry, ConfigTools);
        }
        return separatorCache[id];
    }

    // One warning per entry and message, not one per update...
    function warnItems(index, message) {
        const key = `${index}:${message}`;
        if (itemWarnings[key]) return;
        itemWarnings = Object.assign({}, itemWarnings, { [key]: true });
        const entry = entries.find(e => e !== null && e.index === index);
        console.warn(`[ModuleHost] ${entry ? entry.module + "/" + entry.items : "modules[" + (index - 1) + "]"}: ${message}`);
    }

    // Rebuild the grid entries from the entries and the item lists. The item
    // data is always refreshed; the packed list and the slots only when the
    // keys change (or the entries did: a reload). Slots follow by key...
    function refreshItems(fromItems) {
        const next = Items.expand(entries, itemLists);
        const data = {};
        for (const e of next) if (e.items !== "") data[e.key] = e.item;
        itemByKey = data;
        const oldKeys = Items.keysOf(expanded);
        const newKeys = Items.keysOf(next);
        if (fromItems && Items.sameKeys(oldKeys, newKeys)) return;
        itemsOnly = fromItems;
        expanded = next;
        for (const o of Items.slotOps(oldKeys, newKeys)) {
            if (o.op === "remove") slotModel.remove(o.at, 1);
            else if (o.op === "insert") slotModel.insert(o.at, { key: o.key });
            else slotModel.move(o.from, o.to, 1);
        }
        itemsOnly = false;
    }

    // Key → position, for a slot to find its entry...
    function indexOfKeys(list) {
        const map = {};
        list.forEach((e, i) => { map[e.key] = i; });
        return map;
    }

    // Every distinct module named in the list → its parsed module.json or null...
    function readManifests(list) {
        const result = {};
        for (const raw of list) {
            const name = raw && typeof raw.module === "string" ? raw.module : "";
            if (name !== "" && !result.hasOwnProperty(name)) result[name] = readManifest(name);
        }
        return result;
    }

    // One module.json, or null (Modules.js says why). A name that could
    // leave modules/ is never read...
    function readManifest(name) {
        if (name.indexOf("/") !== -1 || name.indexOf("..") !== -1) return null;
        const view = manifestFile.createObject(root, { path: Quickshell.shellPath(`modules/${name}/module.json`) });
        try {
            return ConfigTools.parseJson(view.text());
        } catch (e) {
            return null;
        } finally {
            view.destroy();
        }
    }

    // After a load: name the entry if the file failed, or if the view
    // forgot to declare part of the contract...
    function checkLoaded(slot) {
        if (slot.status === Loader.Error && slot.entry !== null) console.warn(`[ModuleHost] ${viewPath(slot.entry)}: failed to load`);
        if (slot.status !== Loader.Ready || slot.entry === null || slot.isSeparator) return;
        const wanted = Modules.contract.concat(slot.entry.uses.length > 0 ? ["services"] : [], slot.entry.items !== "" ? ["item"] : []);
        const missing = Modules.missingContract(slot.item, wanted);
        if (missing.length > 0) console.warn(`[ModuleHost] ${slot.entry.module}/${slot.entry.view} does not declare: ${missing.join(", ")}`);
        if (slot.entry.taps.length > 0 && typeof slot.item.tap !== "function")
            console.warn(`[ModuleHost] ${slot.entry.module}/${slot.entry.view} lists taps but has no tap(gesture) function`);
    }

    // Scroll by dy px (down = positive), kept within range...
    function scrollBy(dy) {
        scrollTo(scrollTarget + dy);
    }

    function scrollTo(y) {
        scrollTarget = Math.max(0, Math.min(maxScroll, y));
        scrollY = scrollTarget;
    }

    // The shown view under a point (this item's coordinates), the gestures
    // it takes, its module's name and card (or null), or null over empty space...
    function viewAt(x, y) {
        // Slots sit on the scrolled content...
        y += scrollY;
        for (let i = 0; i < slots.count; i++) {
            const slot = slots.itemAt(i);
            if (slot && slot.item && slot.entry && !slot.isSeparator && x >= slot.x && x < slot.x + slot.width && y >= slot.y && y < slot.y + slot.height)
                return { item: slot.item, taps: slot.entry.taps, module: slot.entry.module, card: slot.entry.card };
        }
        return null;
    }

    // The starting contract values for a view...
    function contractValues(entry, placement, key) {
        if (entry.separator) return { entry: entry, theme: theme };
        const values = { cells: placement.cells, options: entry.options, theme: theme, index: entry.index };
        if (entry.uses.length > 0) values.services = servicesOf(entry);
        if (entry.items !== "") values.item = itemByKey[key];
        return values;
    }

    // Tell the module services which views are shown now: placed on any
    // card of the deck, not only the one in front, so turning a page never
    // waits for a service to start. Item entries always count — their
    // source needs the service to list any item at all...
    function shareServices() {
        if (moduleServices === null || servicesOwner === "") return;
        const placed = expanded.filter((e, i) => e.items === "" && !e.separator && cards.some(c => c[i]));
        const shown = placed.concat(itemEntries);
        moduleServices.setUsers(servicesOwner, shown.map(e => ({ module: e.module, uses: e.uses, services: e.services, options: e.options })));
    }

    // What a view is handed for its "uses" — re-read whenever a service
    // starts or stops (the revision)...
    function servicesOf(entry) {
        // A slot on its way out has no entry...
        if (moduleServices === null || entry === null || entry.separator) return {};
        return moduleServices.revision >= 0 ? moduleServices.servicesFor(entry) : {};
    }

    // The manifest an entry's module name points at (null if none)...
    function manifestFor(raw, manifests) {
        const name = raw && typeof raw.module === "string" ? raw.module : "";
        return manifests.hasOwnProperty(name) ? manifests[name] : null;
    }

    // A view's QML file as a URL...
    function viewPath(entry) {
        if (entry.separator) return Qt.resolvedUrl("Separator.qml").toString();
        return "file://" + Quickshell.shellPath(`modules/${entry.module}/${entry.file}`);
    }

    // An item entry's source file as a URL...
    function sourcePath(entry) {
        return "file://" + Quickshell.shellPath(`modules/${entry.module}/${entry.items}`);
    }

    // Pixels n cells of `cell` px span along one axis, gaps between them included...
    function boxPx(count, cell) {
        return count * cell + (count - 1) * cellGap;
    }
}
