import QtQuick

// The wallpaper's 1×1 view: a glyph, dimmed while cycling is paused.
// left: next wallpaper on Nino's screen (every screen while synced),
// double left: a random one, middle: pause / resume all screens. Right
// opens the card.
Item {
    id: root

    // Handed in by Nino (the module contract)...
    required property var cells
    required property var options
    required property var theme
    required property int index
    // ...plus its "uses": { wallpaper, screen } (a service may be null)...
    required property var services

    readonly property var wallpaper: services.wallpaper
    readonly property string ninoScreen: services.screen ? services.screen.name : ""
    readonly property bool paused: wallpaper !== null && wallpaper.state !== null && wallpaper.state.paused

    Text {
        anchors.fill: parent
        text: root.options.glyph
        color: root.theme.foreground
        opacity: root.paused ? 0.35 : 1
        font.family: root.theme.font.family
        font.styleName: root.theme.font.styleName
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.pixelSize: 1000
        fontSizeMode: Text.Fit
        minimumPixelSize: 4
    }

    // Nino hands over the clicks listed in module.json's "taps"...
    function tap(gesture) {
        if (wallpaper === null || wallpaper.state === null || ninoScreen === "") return;
        if (gesture === "right") wallpaper.next(ninoScreen);
        else if (gesture === "doubleRight") wallpaper.random(ninoScreen);
        else if (gesture === "middle") wallpaper.togglePause();
    }
}
