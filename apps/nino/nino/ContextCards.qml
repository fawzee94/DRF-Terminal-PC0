import QtQuick
import Quickshell
import "../config"
import "Modules.js" as Modules
import "Placement.js" as Placement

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
            onClosed: root.remove(key)
            // A corner card starting to close leaves its stack at once...
            onClosingChanged: if (closing && placeJson !== "null") root.restack(stackKey, placeScreen)
            // The card's view asked for another of its module's cards...
            onOpenCardRequested: (kind, id, args, from) => root.openExtra(module, kind, id, args, from)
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
        toggle(module, card, "centre");
    }

    // Open the module's card (card: { file, width, height, keyboard }) at
    // `spot` ("beside" Nino or "centre" of the cursor's monitor), or close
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
    // margin }) in that corner of Nino's screen, stacked with the open
    // cards of its kind there. Already open: nothing...
    function openExtra(module, kind, id, args, from, place) {
        const key = `${module}/${kind}/${id}`;
        if (indexOf(key) !== -1) return;
        const manifest = ninoSurface.item.readManifest(module);
        const card = manifest === null ? null : Modules.extraCardOf(manifest, module, kind);
        if (card === null) return;
        add(key, module, card, "beside", from, args, place || null);
        if (place) restack(`${module}/${kind}`, openCards.get(openCards.count - 1).placeScreen);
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
        const sizes = members.map(m => ({ width: m.row.cardWidth, height: m.row.cardHeight }));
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
        openCards.append({ key: key, module: module, file: card.file, cardWidth: card.width, cardHeight: card.height,
            keyboard: card.keyboard, spot: spot, usesJson: JSON.stringify(card.uses), servicesJson: JSON.stringify(services),
            argsJson: JSON.stringify(args), buttonsJson: JSON.stringify(card.buttons),
            frameButtons: card.frameButtons, placeJson: JSON.stringify(place),
            stackKey: key.split("/").slice(0, 2).join("/"), placeScreen: ninoSurface.screen ? ninoSurface.screen.name : "",
            fromX: from ? from.x : 0, fromY: from ? from.y : 0, fromWidth: from ? from.width : 0, fromHeight: from ? from.height : 0,
            fromScreen: from ? from.screen : "", owner: from ? from.owner : "" });
        shareServices();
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
