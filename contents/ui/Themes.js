.pragma library

// The themes Immich searches the photos for, by what is in them, and the word of one's own.
//
//   settings "beach snow" + "Oldtimer" ──chosen()──► ids ["beach", "snow", "=Oldtimer"]
//   id ──filter()──► { query, language } of one search

// Fixed themes in the order of the tiles; `query` is English, which every model of Immich knows.
var LIST = [
    { name: "beach", query: "a beach by the sea" },
    { name: "snow", query: "snow" },
    { name: "mountains", query: "mountains" },
    { name: "flowers", query: "flowers" },
    { name: "animals", query: "animals" },
    { name: "food", query: "food on a plate" },
    { name: "party", query: "people celebrating at a party" }
];

// Between the names in the setting
const SEPARATOR = " ";
// Marks the own word among the ids
const OWN = "=";
const FIXED_LANGUAGE = "en";

// The chosen fixed themes, e.g. "snow moon beach" -> ["beach", "snow"]
function names(text) {
    const stored = text.split(SEPARATOR);
    return LIST.map(function(theme) { return theme.name; })
               .filter(function(name) { return stored.includes(name); });
}

// The setting with the theme added, or taken out when it was chosen.
function toggle(text, name) {
    const chosen = names(text);
    const next = chosen.includes(name) ? chosen.filter(function(n) { return n !== name; })
                                       : chosen.concat(name);
    return names(next.join(SEPARATOR)).join(SEPARATOR);
}

// One id per search
function chosen(text, word) {
    const own = word.trim();
    return names(text).concat(own === "" ? [] : [OWN + own]);
}

// The own word among the ids, "" without one
function word(ids) {
    const own = ids.find(function(id) { return id.startsWith(OWN); });
    return own ? own.slice(OWN.length) : "";
}

// The own word is in the user's language, e.g. "de-DE".
function filter(id) {
    if (id.startsWith(OWN)) {
        return { query: id.slice(OWN.length), language: Qt.locale().name.replace("_", "-") };
    }
    const theme = LIST.find(function(t) { return t.name === id; });
    return { query: theme.query, language: FIXED_LANGUAGE };
}
