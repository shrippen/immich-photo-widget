.pragma library

// Leads from one page of the settings to another. Plasma offers nothing for it: this looks for its
// list of pages at the left (AppletConfiguration.qml) and presses the entry, as a click does.
// Built otherwise in another Plasma: null, and the page keeps to words.
//
//   window ─► ... ─► list with openCategory(item) ─► entries with item.source, e.g. ".../configLook.qml"

// function() that opens the page of this file, or null
function opener(root, file) {
    const list = _find(root, function(item) { return typeof item.openCategory === "function"; });
    if (!list) {
        return null;
    }
    const entry = _find(list, function(item) {
        return item.item && item.item.source && String(item.item.source).endsWith(file);
    });
    return entry ? function() { list.openCategory(entry.item); } : null;
}

function _find(item, accepts) {
    if (!item) {
        return null;
    }
    if (accepts(item)) {
        return item;
    }
    for (const child of item.children || []) {
        const found = _find(child, accepts);
        if (found) {
            return found;
        }
    }
    return null;
}
