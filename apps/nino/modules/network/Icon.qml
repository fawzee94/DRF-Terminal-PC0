import QtQuick
import Quickshell.Networking
import "Network.js" as Network

// A glyph for the connection status: wired, wifi bars, no internet, wifi
// off or offline. No clicks of its own.
Item {
    id: root

    // Handed in by Nino (the module contract)...
    required property var cells
    required property var options
    required property var theme
    required property int index

    // Every network device NetworkManager knows (wired, wifi)...
    readonly property var devices: Networking.devices.values
    readonly property var wifiDevices: devices.filter(d => d.type === DeviceType.Wifi)
    // The wifi network we're on, if any (first wifi device that has one)...
    readonly property var wifiNetwork: connectedWifi()
    // Plain facts for Network.js to decide on...
    readonly property var status: ({
        wired: devices.some(d => d.type === DeviceType.Wired && d.connected),
        wifiStrength: wifiNetwork ? wifiNetwork.signalStrength : null,
        hasWifi: wifiDevices.length > 0,
        wifiEnabled: Networking.wifiEnabled,
        // Portal (a login page) counts as no internet; Unknown doesn't...
        noInternet: [NetworkConnectivity.None, NetworkConnectivity.Portal, NetworkConnectivity.Limited]
            .includes(Networking.connectivity)
    })

    Text {
        anchors.fill: parent
        text: Network.glyphFor(root.status, root.options.glyphs)
        color: root.theme.foreground
        font.family: root.theme.font.family
        font.styleName: root.theme.font.styleName
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: 1000
        fontSizeMode: Text.Fit
        minimumPixelSize: 4
    }

    // A wifi device's networks are a model too; find the connected one...
    function connectedWifi() {
        for (const d of wifiDevices) {
            const n = d.networks.values.find(n => n.connected);
            if (n) return n;
        }
        return null;
    }
}
