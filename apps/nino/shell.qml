import QtQuick
import Quickshell
import Quickshell.Wayland
import "config"
import "lib"
import "nino"
import "lib/Glide.js" as Glide
import "nino/AnimationStyles.js" as AnimationStyles

// Orchestration root: config → lib components → Nino policy. Still one
// hardcoded Nino — nothing per-instance yet.
ShellRoot {
    // Nino's content, shown on whichever monitor it's on...
    MultiScreenSurface {
        id: ninoSurface
        // Tag for compositor rules (blur, opacity...)...
        namespace: "nino"
        // mango only offers "top" (under fullscreen AND scratchpads) or
        // "overlay" (over everything) to layer-shell (lore.md L57). Overlay:
        // never hidden behind a scratchpad. See docs/open_items.md.
        layer: WlrLayer.Overlay
        item: Body { id: ninoBody; moduleServices: ninoServices }
        // How Nino travels to a new spot (animations.follow): always Glide.js, with
        // settings from the menu ("none" = infinite speed, a jump)...
        chaseStep: (pos, target, velocity, dt, s) =>
            Glide.glideStep(pos, target, velocity, dt, s.speed, s.easeMs, s.catchUp)
        chaseSettings: AnimationStyles.followSettings(ConfigLoader.data.animations.follow)
        // Avoid means never in the way: clicks pass through Nino even when
        // a fast move briefly slides it under the cursor. Hidden or
        // covered by the deck view: likewise...
        clickThrough: ninoPosition.contact === "avoid" || ninoCues.away
        // Screen crossing (animations.screenCross): held at monitor edges,
        // popping over once dragged or followed far enough past...
        edgeHold: ConfigLoader.data.animations.screenCross.style !== "none"
        dragPopDistance: ConfigLoader.data.animations.screenCross.dragPopDistance
        pointerPopDistance: ConfigLoader.data.animations.screenCross.followPopDistance
        // Only with screen "cursor" does the cursor push Nino across an
        // edge — on a fixed monitor nothing pops it over...
        pointer: ninoPosition.screen === "cursor" ? ninoPosition.freshCursor : null
        // Call down, signal up: the surface reports the drop, the policy decides...
        onDragEnded: ninoPosition.dropped()
        // The system's drag distance: less movement than this is a click...
        dragThreshold: Qt.styleHints.startDragDistance
        // Pressed: brought above any card covering it...
        onPressedOn: stacking.raise(ninoSurface)
    }

    // Which of Nino and its cards is on top (all share one layer)...
    Stacking {
        id: stacking
        Component.onCompleted: opened(ninoSurface)
    }

    // Target, screen and contact: where Nino sits — moves Nino via the surface...
    PositionState {
        id: ninoPosition
        surface: ninoSurface
        stateName: ninoBody.shownState
        // Hidden: no cursor polling...
        paused: ninoCues.hidden
    }

    // One running copy of each service the shown views and open cards use,
    // Nino's cursor shared among them...
    // A service's openCard opens that card beside Nino (or in a corner)...
    ModuleServices {
        id: ninoServices
        cursor: ninoPosition.cursor
        screen: ninoScreen
        onCardRequested: (module, kind, id, args, place) => contextCards.openExtra(module, kind, id, args, null, place)
    }

    // Modules from the config's "desktop" list: their services run
    // whatever the state (a wallpaper)...
    DesktopModules {
        moduleServices: ninoServices
        readManifest: name => ninoSurface.item.readManifest(name)
    }

    // The screen Nino is on, as the reserved "screen" service: a name kept
    // current, nothing to start or stop...
    QtObject {
        id: ninoScreen
        readonly property string name: ninoSurface.screen ? ninoSurface.screen.name : ""
        function request() {}
        function release() {}
    }

    // Feedback animations (state pulse, drag hold, launch, close). Call
    // down, signal up: once the close animation is done, the shell exits...
    Cues {
        id: ninoCues
        body: ninoSurface.item
        placement: ninoPosition
        surface: ninoSurface
        // Out of sight on the deck view's screen while it's open; it keeps
        // moving, so on another screen it shows...
        covered: deckView.open && ninoSurface.screen === deckView.screen
        onClosed: shellExit.exit()
    }

    // Clicks on Nino: to the module under them, else the config's command...
    // A view's card-opening click (left, or the card's openOn) toggles its card...
    ClickRouting {
        surface: ninoSurface
        body: ninoSurface.item
        onCardToggled: (module, card) => contextCards.toggle(module, card)
    }

    // The open context cards, each in its own window beside Nino...
    ContextCards {
        id: contextCards
        ninoSurface: ninoSurface
        ninoPosition: ninoPosition
        theme: ninoSurface.item.theme
        moduleServices: ninoServices
        stacking: stacking
    }

    // The deck view: the deck state's cards spread over Nino's screen...
    DeckView {
        id: deckView
        ninoSurface: ninoSurface
        moduleServices: ninoServices
        contextCards: contextCards
        // Opening covers everything: nothing's known to be on top...
        onOpenChanged: if (open) stacking.forget()
    }

    // The flock: a flock state's pages flying around Nino, its leader...
    FlockView {
        id: flockView
        ninoSurface: ninoSurface
        moduleServices: ninoServices
        stateConfig: ninoBody.stateConfig
        ninoPosition: ninoPosition
        contextCards: contextCards
        leaderHovered: ninoBody.hovered
        // Nino out of sight (hidden, or covered by the deck view): folded...
        hidden: ninoCues.away
    }

    // A critical notification whenever reading the config found problems...
    ConfigAlert {}

    // Ends this process — Qt.quit() does nothing in Quickshell...
    ShellExit { id: shellExit }

    // No states in config: no Nino to show, so the shell ends...
    Component.onCompleted: {
        if (ConfigLoader.data.states === undefined) {
            console.warn("[shell] config has no states — no Nino, exiting");
            shellExit.exit();
        }
    }

    // `qs ipc call shell reloadConfig` / `moveTo x y` / `setTarget name` /
    // `setScreen name` / `setContact name` / `setState name` / `toggleCard module` / `toggleDeckView` / `toggleFold` / `toggleHidden` / `quit`...
    ShellIpc { surface: ninoSurface; placement: ninoPosition; cues: ninoCues; cards: contextCards; deckView: deckView; flockView: flockView }
}
