import QtQuick
import "Recipe.js" as Recipe

// The hold shape: while `active`, the target shows the recipe's "away"
// look; when it ends, it goes back to rest. Each change starts from
// wherever it is, so a quick on-off-on never jumps.
// Reusable: handed everything, no project config.
QtObject {
    id: root

    // The object whose properties are animated...
    property var target: null
    // [{ property, to, rest }] — empty means nothing to animate...
    property var recipe: []
    // Each way (going away, coming back), and its curve...
    property int durationMs: 120
    property string curve: "linear"
    // Whatever this hold is tied to: on = away look, off = rest...
    property bool active: false
    // 0 = resting look, 1 = away look...
    property real progress: 0
    // The recipe last applied, to tidy up after when it's swapped...
    property var previousRecipe: []

    // Head for 1 or 0 from wherever it is now. Set imperatively, not by a
    // binding, so the new end is in place before the restart...
    onActiveChanged: {
        animation.to = active ? 1 : 0;
        animation.restart();
    }
    onProgressChanged: apply()
    // A new recipe mid-animation (e.g. a config reload): put back what
    // only the old one touched, then show the new one at this progress...
    onRecipeChanged: {
        write(Recipe.dropped(previousRecipe, recipe));
        previousRecipe = recipe;
        apply();
    }
    // Changed-handlers don't fire for the starting recipe, so note it here...
    Component.onCompleted: previousRecipe = recipe

    property NumberAnimation animation: NumberAnimation {
        target: root
        property: "progress"
        duration: root.durationMs
        easing.type: Easing[Recipe.easingName(root.curve)]
    }

    // Put this progress's values on the target...
    function apply() {
        if (!target) return;
        write(Recipe.blend(recipe, progress));
    }

    // Assign each value onto the target...
    function write(values) {
        if (!target) return;
        for (const key of Object.keys(values)) target[key] = values[key];
    }
}
