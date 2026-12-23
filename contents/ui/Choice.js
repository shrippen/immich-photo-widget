.pragma library

// A choice of albums or people: the IDs as text ("a,b"), their names as a list in the same order.

const SEPARATOR = ",";

// "a,b" -> ["a", "b"]
function ids(text) {
    return text.split(SEPARATOR).filter(function(id) { return id !== ""; });
}

function read(idText, names) {
    return { ids: ids(idText), names: names.slice() };
}

// A new choice with the entry added, or taken out when it was chosen.
function toggle(choice, id, name) {
    const chosen = { ids: choice.ids.slice(), names: choice.names.slice() };
    const at = chosen.ids.indexOf(id);
    if (at >= 0) {
        chosen.ids.splice(at, 1);
        chosen.names.splice(at, 1);
        return chosen;
    }
    chosen.ids.push(id);
    chosen.names.push(name);
    return chosen;
}

function idText(choice) {
    return choice.ids.join(SEPARATOR);
}
