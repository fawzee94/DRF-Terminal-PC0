import QtQuick
import Quickshell
import "Services.js" as Services

// Module services: one running copy of every service a shown view, an
// open card or a desktop entry uses — made when its first user appears,
// destroyed after its last goes, handed its options (Services.optionsFor). Nino's own services (the cursor) are switched on and off
// instead (request/release). Every owner of users (each ModuleHost, the
// context cards) reports its whole current list with setUsers().
Item {
    id: root

    // Nino's own cursor service, handed in (it is never made or destroyed here)...
    required property var cursor
    // The screen Nino is on ({ name }), handed in the same way...
    required property var screen

    // Bumps on every start or stop: bindings read it to pick up services...
    property int revision: 0

    // Nino's services by their reserved names...
    readonly property var own: ({ cursor: cursor, screen: screen })
    readonly property var reserved: Object.keys(own)
    // Each owner's users ({ owner: [users] }), the users per service last
    // counted, and the running services ({ key: object or null })...
    property var owners: ({})
    property var counted: ({})
    property var running: ({})
    // The options last handed to each running module service, as JSON...
    property var given: ({})
    // Owners handed out so far, and warnings already printed...
    property int ownersMade: 0
    property var warned: ({})

    // A running service asked for one of its module's cards (openCard;
    // `place` optional: { corner, margin })...
    signal cardRequested(string module, string kind, string id, var args, var place)

    // A new owner's id, for setUsers()...
    function newOwner() {
        ownersMade++;
        return "owner" + ownersMade;
    }

    // An owner's users now (none = it's gone): start what has its first
    // user, stop what lost its last...
    function setUsers(owner, users) {
        const next = Object.assign({}, owners);
        if (users.length > 0) next[owner] = users;
        else delete next[owner];
        owners = next;
        warnOnce(users);
        const after = Services.counts(owners, reserved);
        const change = Services.diff(counted, after);
        counted = after;
        // New options (a config reload) reach services already running...
        if (change.start.length === 0 && change.stop.length === 0) return refreshOptions();
        const now = Object.assign({}, running);
        for (const key of change.stop) stop(key, now);
        for (const key of change.start) start(keyInfo(key), now);
        running = now;
        refreshOptions();
        revision++;
    }

    // Hand every running module service its options again where they changed...
    function refreshOptions() {
        const next = {};
        for (const key of Object.keys(running)) {
            const service = running[key];
            if (key.indexOf("nino/") === 0 || !service) continue;
            const options = Services.optionsFor(key, owners, reserved);
            next[key] = JSON.stringify(options);
            if (next[key] !== given[key] && "options" in service) service.options = options;
        }
        given = next;
    }

    // What a user is handed: { <name>: service or null }...
    function servicesFor(user) {
        return Services.servicesFor(user, running, reserved);
    }

    // Start one service into `now`: Nino's is requested, a module's made...
    function start(info, now) {
        if (info.module === "nino") {
            own[info.name].request();
            now[info.key] = own[info.name];
            return;
        }
        const component = Qt.createComponent("file://" + Quickshell.shellPath(`modules/${info.module}/${info.file}`));
        if (component.status !== Component.Ready) {
            console.warn(`[ModuleServices] ${info.key}: failed to load — ${component.errorString()}`);
            now[info.key] = null;
            return;
        }
        // A service that doesn't declare "options" simply never sees them...
        const options = Services.optionsFor(info.key, owners, reserved);
        given = Object.assign({}, given, { [info.key]: JSON.stringify(options) });
        const service = component.createObject(root, { options: options });
        now[info.key] = service;
        handServices(info, service);
        // A service may declare `signal openCard(kind, id, args, place)`:
        // passed up with its module's name (the connection dies with the service)...
        if (service && service.openCard && service.openCard.connect)
            service.openCard.connect((kind, id, args, place) => root.cardRequested(info.module, kind, id, args, place));
    }

    // A service whose module.json entry lists "uses" (another module's
    // service, or Nino's screen) gets them as `services`, kept live as
    // services start and stop. Borrowed only: they aren't counted.
    // ponytail: a reserved service a service uses isn't requested (the
    // cursor wouldn't poll); count service users if one ever needs it.
    // ponytail: uses come from a view or desktop user of the module, not
    // from cards (they don't carry serviceUses)...
    function handServices(info, service) {
        const uses = Services.serviceUsesFor(info.key, owners);
        if (!service || uses.length === 0 || !("services" in service)) return;
        const user = { module: info.module, uses: uses, services: {} };
        // Nino's own are always there for a service (as "nino/<name>"),
        // whether or not a view is using them right now...
        const ownKeys = {};
        for (const name of reserved) ownKeys["nino/" + name] = own[name];
        // Qt.binding: re-read whenever `running` is replaced...
        service.services = Qt.binding(() => Services.servicesFor(user, Object.assign({}, ownKeys, root.running), root.reserved));
    }

    // Stop one service in `now`: Nino's is released, a module's destroyed...
    function stop(key, now) {
        const service = now[key];
        if (key.indexOf("nino/") === 0) service.release();
        else if (service) service.destroy();
        delete now[key];
    }

    // The key's details (module, name, file), from any user asking for it...
    function keyInfo(key) {
        for (const owner of Object.keys(owners))
            for (const user of owners[owner])
                for (const k of Services.keysOf(user, reserved).keys)
                    if (k.key === key) return k;
        return null;
    }

    // Print each distinct problem with the users' names once...
    function warnOnce(users) {
        for (const user of users)
            for (const text of Services.keysOf(user, reserved).warnings) {
                if (warned[text]) continue;
                warned[text] = true;
                console.warn(`[ModuleServices] ${text}`);
            }
    }
}
