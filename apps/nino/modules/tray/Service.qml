import QtQuick
import Quickshell.Services.SystemTray

// The tray service: the apps in the system tray that have something to
// show (Passive ones hidden), in the tray's order. Each is Quickshell's
// SystemTrayItem (id, title, icon, status, menu, activate()...). Opens
// their menus as menu cards (openCard).
Item {
    id: root

    // Re-read whenever an app comes, goes or changes its status...
    readonly property var items: SystemTray.items.values.filter(item => item.status !== Status.Passive)

    // Asks Nino for one of the module's cards...
    signal openCard(string kind, string id, var args, var place)

    // The app's menu, as a menu card beside Nino...
    function openMenu(item) {
        openCard("menu", item.id, { itemId: item.id }, null);
    }

    // The tray app with this id (shown or not), or null once it's gone...
    function itemById(id) {
        return SystemTray.items.values.find(item => item.id === id) || null;
    }
}
