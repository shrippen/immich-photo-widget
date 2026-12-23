.pragma library

// Settings offered in steps: a stored value between two steps shows as the nearest one.

// ([5, 10, 30], 12) -> 1; the lower step when both are as near
function nearest(steps, value) {
    let best = 0;
    for (let i = 1; i < steps.length; i++) {
        if (Math.abs(steps[i] - value) < Math.abs(steps[best] - value)) {
            best = i;
        }
    }
    return best;
}
