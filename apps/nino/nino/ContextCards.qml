import QtQuick
import Quickshell
import "../config"
import "Modules.js" as Modules
import "Placement.js" as Placement
import "../lib/ScreenSpace.js" as ScreenSpace

// The open context cards: at most one control-panel card per module, plus
// any other cards a module opens itself (openExtra — e.g. sticky notes).
// toggle() opens a module's card or closes it; toggleNamed() does the same
// for a module named over IPC. Each card has a key — the module, or
// "module/kind/id" — and leaves the list once its close animation is over.
Scope {
    id: root

    // Nino's surface and placement, and the theme views get — handed in,
    // passed on to every card...
    required property var ninoSurface
    required property var ninoPosition
    required property var theme
    // The module services: an open card that lists "uses" counts as a user...
    required property var moduleServices
    readonly property string servicesOwner: "cards"
    // A keyboard card is open (it holds the keyboard)...
    property bool keyboardOpen: false
    // Bumped on every open and close, so each popup re-reads its chain...
    property int chainRevision: 0
    // Cards named over IPC, waiting for one cursor reading to open centred
    // on its monitor: module → card. Made before the reading, a card's
    // windows would start on the wrong screen and never get the keys
    // (lore.md L97)...
    property var waiting: ({})

    // The awaited reading (the next one after asking is fresh)...
    Connections {
        target: root.ninoPosition.cursor
        enabled: Object.keys(root.waiting).length > 0
        function onLastReadingChanged() { root.openWaiting(); }
    }

    // While a popup is open, a click anywhere but the popups and Nino
    // closes every popup chain...
    PopupCatcher {
        active: root.chainRevision >= 0 && root.popupBoxes().length > 0
        holes: root.chainRevision >= 0 ? root.popupBoxes().concat([root.ninoBox()]) : []
        onClicked: root.closeAllPopups()
    }

    // One row per open card. A ListModel, not a JS array: adding or
    // removing a row leaves the other cards alone (a new array would
    // rebuild every card)...
    ListModel { id: openCards }

    Instantiator {
        id: cards
        model: openCards
        delegate: ContextCard {
            ninoSurface: root.ninoSurface
            ninoPosition: root.ninoPosition
            theme: root.theme
            moduleServices: root.moduleServices
            // The first popup of a chain hands its keys to the chain's newest...
            keyTarget: popup && root.chainRevision >= 0 ? root.newestPopupBody(key) : null
            onClosed: root.remove(key)
            onClosingChanged: if (closing) root.closingStarted(key, popup, placeJson, stackKey, placeScreen)
            // The card's view asked for another of its module's cards...
            onOpenCardRequested: (kind, id, args, from) => root.openExtra(module, kind, id, args, from)
            onCloseChainRequested: root.closeChain(key)
        }
    }

    // A module named over IPC: its card opens centred on the cursor's
    // monitor, or closes. A module no state lists is inert — warned,
    // nothing else; so is one without a card...
    function toggleNamed(module) {
        if (!Modules.listedIn(ConfigLoader.data.states, module)) {
            console.warn(`[ContextCards] ${module}: in no state's modules, so it can't be reached`);
            return;
        }
        const manifest = ninoSurface.item.readManifest(module);
        const card = manifest === null ? null : Modules.cardOf(manifest, module);
        if (card === null) {
            console.warn(`[ContextCards] ${module}: no card to open`);
            return;
        }
        // Open (or opening): close it...
        if (indexOf(module) !== -1) {
            toggle(module, card);
            return;
        }
        // Still waiting for its reading: a second toggle cancels...
        if (waiting[module] !== undefined) {
            const rest = Object.assign({}, waiting);
            delete rest[module];
            setWaiting(rest);
            return;
        }
        setWaiting(Object.assign({}, waiting, { [module]: card }));
    }

    // The reading is in: every waiting card opens in the middle of the
    // cursor's monitor (on no monitor — a dead zone — the first one)...
    function openWaiting() {
        const p = ninoPosition.cursor.lastReading;
        const monitor = ScreenSpace.screenAt(Quickshell.screens, p.x, p.y) || Quickshell.screens[0];
        const centre = { x: monitor.x + monitor.width / 2, y: monitor.y + monitor.height / 2, width: 0, height: 0, screen: monitor.name, owner: "" };
        const ready = waiting;
        setWaiting({});
        for (const module of Object.keys(ready)) add(module, module, ready[module], "centre", centre, null, null);
    }

    // Swaps the waiting list, holding the cursor reader while it's not
    // empty (asked once, handed back once)...
    function setWaiting(next) {
        const was = Object.keys(waiting).length > 0;
        const now = Object.keys(next).length > 0;
        waiting = next;
        if (now && !was) ninoPosition.cursor.request();
        if (was && !now) ninoPosition.cursor.release();
    }

    // Open the module's card (card: { file, width, height, keyboard }) at
    // `spot` ("beside" Nino, or "centre": at `from`'s point), or close
    // it if it's open. A card already closing is left to finish. `from`
    // (optional): { x, y, width, height, screen, owner } — spawn beside that
    // box instead (centre in global px, screen name), always taking clicks,
    // and remember who opened it (closeOwnedBy)...
    function toggle(module, card, spot, from) {
        const i = indexOf(module);
        if (i === -1) {
            add(module, module, card, spot || "beside", from, null, null);
            return;
        }
        const open = cards.objectAt(i);
        if (open !== null && !open.closing) open.close();
    }

    // Open another of the module's cards — kind from module.json "cards",
    // `id` telling copies apart (a note's file), `args` for its view —
    // beside `from` (the card that asked), or with `place` ({ corner,
    // margin, screen? }) in that corner of Nino's screen (or the screen
    // `place` names), stacked with the open cards of its kind there.
    // Already open: nothing...
    function openExtra(module, kind, id, args, from, place) {
        const key = `${module}/${kind}/${id}`;
        if (indexOf(key) !== -1) return;
        const manifest = ninoSurface.item.readManifest(module);
        const card = manifest === null ? null : Modules.extraCardOf(manifest, module, kind);
        if (card === null) return;
        // One menu at a time: a new popup closes the other chains, or —
        // opened from a popup — the other popups that one opened...
        if (card.popup && from && isPopup(from.owner)) closeOwnedBy(from.owner);
        else if (card.popup) closeAllPopups();
        add(key, module, card, "beside", from, args, place || null);
        if (place) restack(`${module}/${kind}`, openCards.get(openCards.count - 1).placeScreen);
    }

    // A card started closing: a corner card leaves its stack at once; a
    // popup takes the popups it opened with it...
    function closingStarted(key, popup, placeJson, stackKey, placeScreen) {
        if (placeJson !== "null") restack(stackKey, placeScreen);
        if (popup) closeOwnedBy(key);
        chainRevision++;
    }

    // Every open popup's box (global px, top-left), for the catcher...
    function popupBoxes() {
        const boxes = [];
        for (let i = 0; i < openCards.count; i++) {
            const open = cards.objectAt(i);
            if (open === null || open.closing || !open.popup) continue;
            const b = open.box();
            boxes.push({ x: b.x - b.width / 2, y: b.y - b.height / 2, width: b.width, height: b.height });
        }
        return boxes;
    }

    // Nino's box (global px, top-left), live as it moves...
    function ninoBox() {
        const nino = ninoSurface.item;
        return { x: ninoSurface.globalX - nino.width / 2, y: ninoSurface.globalY - nino.height / 2, width: nino.width, height: nino.height };
    }

    // Close every open popup (the first of each chain takes the rest)...
    function closeAllPopups() {
        for (let i = openCards.count - 1; i >= 0; i--) {
            const open = cards.objectAt(i);
            if (open !== null && !open.closing && open.popup && !isPopup(openCards.get(i).owner)) open.close();
        }
    }

    // Close the popup chain `key` is in: from its first popup down...
    function closeChain(key) {
        let first = key;
        while (isPopup(openCards.get(indexOf(first)).owner)) first = openCards.get(indexOf(first)).owner;
        const open = cards.objectAt(indexOf(first));
        if (open !== null && !open.closing) open.close();
    }

    // The body of the newest open popup in the chain starting at `key`
    // (following who opened whom), or null: none past `key` itself...
    function newestPopupBody(key) {
        let newest = null;
        for (let i = 0; i < openCards.count; i++) {
            const open = cards.objectAt(i);
            if (openCards.get(i).owner !== key || open === null || open.closing || !open.popup) continue;
            newest = newestPopupBody(openCards.get(i).key) || open.body;
        }
        return newest;
    }

    // Put a corner stack in place: its open cards on that screen, not
    // closing, oldest nearest the corner (Placement.cornerStack). A new
    // card jumps there, the others glide...
    function restack(stackKey, screenName) {
        const members = [];
        for (let i = 0; i < openCards.count; i++) {
            const row = openCards.get(i);
            const open = cards.objectAt(i);
            if (row.stackKey === stackKey && row.placeScreen === screenName && open !== null && !open.closing) members.push({ row: row, card: open });
        }
        if (members.length === 0) return;
        const place = JSON.parse(members[0].row.placeJson);
        const monitor = Quickshell.screens.find(s => s.name === screenName) || Quickshell.screens[0];
        const sizes = members.map(m => ({ width: m.row.cardWidth, height: m.card.body.height }));
        const spots = Placement.cornerStack(place.corner, place.margin, sizes, monitor, 8);
        members.forEach((m, i) => m.card.stackAt(spots[i], monitor));
    }

    // Add a card's row. A ListModel can't hold lists or objects, so its
    // uses, its module's services, its args and its corner `place` (null:
    // none) go in as JSON text; a corner card's stack is its module/kind
    // on Nino's screen now...
    function add(key, module, card, spot, from, args, place) {
        const manifest = ninoSurface.item.readManifest(module);
        const services = manifest === null ? {} : Modules.servicesOf(manifest, module);
        // Only a chain's first popup takes the keyboard; the ones it opens
        // get their keys from it...
        const popupChild = card.popup === true && from !== undefined && from !== null && isPopup(from.owner);
        openCards.append({ key: key, module: module, file: card.file, cardWidth: card.width, cardHeight: card.height, fitHeight: card.fitHeight,
            keyboard: card.keyboard && !popupChild, popup: card.popup === true, spot: spot, usesJson: JSON.stringify(card.uses), servicesJson: JSON.stringify(services),
            argsJson: JSON.stringify(args), buttonsJson: JSON.stringify(card.buttons),
            frameButtons: card.frameButtons, placeJson: JSON.stringify(place),
            stackKey: key.split("/").slice(0, 2).join("/"), placeScreen: place && place.screen ? place.screen : ninoSurface.screen ? ninoSurface.screen.name : "",
            fromX: from ? from.x : 0, fromY: from ? from.y : 0, fromWidth: from ? from.width : 0, fromHeight: from ? from.height : 0,
            fromScreen: from ? from.screen : "", owner: from ? from.owner : "" });
        shareServices();
        chainRevision++;
    }

    // Is the open card with this key a popup?
    function isPopup(key) {
        const i = indexOf(key);
        return i !== -1 && openCards.get(i).popup;
    }

    // Close every card `owner` opened (each plays its close animation)...
    function closeOwnedBy(owner) {
        // Backwards: with close style "none" a card's row goes at once,
        // and counting up would then skip the row sliding into its place...
        for (let i = openCards.count - 1; i >= 0; i--) {
            const open = cards.objectAt(i);
            if (openCards.get(i).owner === owner && open !== null && !open.closing) open.close();
        }
    }

    // Drop the card's row (the card is destroyed with it)...
    function remove(key) {
        const i = indexOf(key);
        if (i !== -1) openCards.remove(i);
        shareServices();
        chainRevision++;
    }

    // Tell the module services which open cards use what...
    function shareServices() {
        const users = [];
        for (let i = 0; i < openCards.count; i++) {
            const row = openCards.get(i);
            users.push({ module: row.module, uses: JSON.parse(row.usesJson), services: JSON.parse(row.servicesJson) });
        }
        moduleServices.setUsers(servicesOwner, users);
        // Every open and close comes through here — a good moment to recount...
        keyboardOpen = users.length > 0 && anyKeyboard();
    }

    // Is any open card a keyboard card?
    function anyKeyboard() {
        for (let i = 0; i < openCards.count; i++) {
            if (openCards.get(i).keyboard) return true;
        }
        return false;
    }

    // The row of the card with this key (a module's own card: the
    // module's name), or −1...
    function indexOf(key) {
        for (let i = 0; i < openCards.count; i++) {
            if (openCards.get(i).key === key) return i;
        }
        return -1;
    }
}
