import QtQuick
import "../config"
import "../lib/ConfigTools.js" as ConfigTools
import "Modules.js" as Modules

// The config's "desktop" list: modules that run whatever the state (a
// wallpaper). Each entry is a services user asking for every service its
// module has, with its options — they start with Nino and stop when the
// entry leaves the list (a config reload).
QtObject {
    id: root

    // Where users are reported, and how a module.json is read — handed in...
    required property var moduleServices
    required property var readManifest

    // One owner name for all desktop entries...
    readonly property string servicesOwner: "desktop"
    // Every good entry, re-resolved on each config reload...
    readonly property var users: resolveAll(ConfigLoader.data.desktop || [])

    onUsersChanged: moduleServices.setUsers(servicesOwner, users)
    Component.onCompleted: moduleServices.setUsers(servicesOwner, users)
    Component.onDestruction: moduleServices.setUsers(servicesOwner, [])

    // The list's entries → users; bad ones dropped (Modules.js warns)...
    function resolveAll(list) {
        return list.map((raw, i) => {
            const name = raw && typeof raw.module === "string" ? raw.module : "";
            const manifest = name === "" ? null : readManifest(name);
            return Modules.resolveDesktop(raw, i, manifest, ConfigLoader.schema.desktopEntry, ConfigTools);
        }).filter(user => user !== null);
    }
}
