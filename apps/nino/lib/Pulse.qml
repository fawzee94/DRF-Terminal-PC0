import QtQuick
import "Recipe.js" as Recipe

// The pulse shape: play() goes from the resting look to the recipe's
// "away" look and back, in one go. Playing again mid-pulse carries on
// from wherever it is.
// Reusable: handed everything, no project config.
QtObject {
    id: root

    // The object whose properties are animated...
    property var target: null
    // [{ property, to, rest }] — empty means nothing to animate...
    property var recipe: []
    // The whole pulse, there and back, and its curve...
    property int durationMs: 220
    property string curve: "linear"
    // 0 = resting look, 1 = away look...
    property real progress: 0
    // The recipe last applied, to tidy up after when it's swapped...
    property var previousRecipe: []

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

    // Out to 1, then back to 0. No `from`: each half starts from the
    // current progress, so a replay mid-pulse doesn't jump...
    property SequentialAnimation animation: SequentialAnimation {
        NumberAnimation {
            target: root
            property: "progress"
            to: 1
            duration: root.durationMs / 2
            easing.type: Easing[Recipe.easingName(root.curve)]
        }
        NumberAnimation {
            target: root
            property: "progress"
            to: 0
            duration: root.durationMs / 2
            easing.type: Easing[Recipe.easingName(root.curve)]
        }
    }

    // Start (or restart) the pulse...
    function play() {
        if (!target || recipe.length === 0) return;
        animation.restart();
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
