import QtQuick
import Quickshell.Io
import "../config"

// Shell-level IPC: commands about the whole project, not about one
// instance (there's no per-instance IPC yet — see docs/open_items.md).
// A thin wrapper only — the actual work happens in ConfigLoader,
// MultiScreenSurface and PositionState. See docs/code_rules.md "Project parts" (ipc).
Item {
    id: root

    // The multi-screen surface showing Nino, handed in by shell.qml. Kept
    // out here, not on the IpcHandler, because every IpcHandler property
    // gets published over IPC and an object can't be (lore.md L61)...
    required property var surface
    // Where Nino sits (its three switches), handed in by shell.qml...
    required property var placement
    // Nino's feedback cues — quitting plays their close animation first...
    required property var cues
    // The open context cards — a module's card can be opened by name...
    required property var cards
    // The deck view — opened and closed by name-less toggle...
    required property var deckView
    // The flock — folded and let out by toggle...
    required property var flockView

    IpcHandler {
        target: "shell"

        // The only way a reload ever happens — nothing watches config.json
        // for changes, by design...
        function reloadConfig(): void { ConfigLoader.reload(); }

        // Send Nino to a global point — refused in a dead zone (lore.md L25)...
        function moveTo(x: int, y: int): void { root.surface.moveTo(x, y); }

        // Same, but travelling there smoothly instead of jumping...
        function glideTo(x: int, y: int): void { root.surface.glideTo(x, y); }

        // What Nino's spot is measured from: "anchor", "free" or "cursor"...
        function setTarget(name: string): void { root.placement.setTarget(name); }

        // Which monitor it lives on: "fixed" or "cursor"...
        function setScreen(name: string): void { root.placement.setScreen(name); }

        // "avoid" (click-through, dodges the cursor) or "interact"...
        function setContact(name: string): void { root.placement.setContact(name); }

        // Nino's state: a name from config's states...
        function setState(name: string): void { root.surface.item.setState(name); }

        // Call Nino under the cursor, reachable: interact, anchor → free...
        function summon(): void { root.placement.summon(); }

        // Next target / state in config's targetCycle / stateCycle...
        function cycleTargets(): void { root.placement.cycleTarget(); }
        function cycleStates(): void { root.surface.item.cycleState(); }

        // Cell outlines on / off — config's debugGrid again on reload...
        function toggleDebugGrid(): void { root.surface.item.toggleDebugGrid(); }

        // Flip screen fixed ↔ cursor, contact avoid ↔ interact...
        function toggleFixedScreen(): void { root.placement.toggleScreen(); }
        function toggleInteract(): void { root.placement.toggleContact(); }

        // Open (centred on the cursor's monitor) or close a module's card —
        // only a module some state lists (bind `toggleCard launcher`)...
        function toggleCard(module: string): void { root.cards.toggleNamed(module); }

        // Spread the deck state's cards over the screen, or put them away...
        function toggleDeckView(): void { root.deckView.toggle(); }

        // A flock state's pages: fly into Nino, or back out...
        // The deck view's cards while it's open, else the flock's...
        function toggleFold(): void {
            if (root.deckView.open) root.deckView.toggleFold();
            else root.flockView.toggleFold();
        }

        // Hide Nino's card (close cue, click-through, still running) or show it...
        function toggleHidden(): void { root.cues.toggleHidden(); }

        // Play the close animation, then exit (bind this in mango)...
        function quit(): void { root.cues.close(); }
    }
}
