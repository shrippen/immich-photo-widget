.pragma library
.import "Database.js" as Database
.import "PhotoSource.js" as Source

// The server and the photos each widget shows, so that the wallpaper can take them over:
//
//   widget ──save()──► widget_choice ──latest()──► setup of the wallpaper
//
// The key is not here: that is in the wallet.

const CREATE = "CREATE TABLE IF NOT EXISTS widget_choice "
             + "(widget TEXT PRIMARY KEY, choice TEXT NOT NULL, changed REAL NOT NULL)";

// How many photos and how fast stays with each: a wallpaper turns more slowly.
const TIME = ["period", "inSeason"];

// Which photos, out of what has the settings as properties, e.g. a page with prefix "cfg_"
function photosOf(settings, prefix = "") {
    const photos = Source.valuesOf(settings, prefix);
    TIME.forEach(function(name) { photos[name] = settings[prefix + name]; });
    return photos;
}

// The same with their server
function choiceOf(settings) {
    const choice = photosOf(settings);
    choice.serverUrl = settings.serverUrl;
    // Plasma's lists of texts are no arrays, and would be stored as objects.
    ["albumName", "personName"].forEach(function(name) { choice[name] = Array.from(choice[name] || []); });
    return choice;
}

// Written only when it is another one: the widget changed last counts, not the one started last.
function save(widget, choice, now) {
    const text = JSON.stringify(choice);
    Database.run(function(tx) {
        tx.executeSql(CREATE);
        const rows = tx.executeSql("SELECT choice FROM widget_choice WHERE widget = ?", [widget]).rows;
        if (rows.length === 0 || rows.item(0).choice !== text) {
            tx.executeSql("INSERT OR REPLACE INTO widget_choice VALUES (?, ?, ?)", [widget, text, now]);
        }
    });
}

// What is noted of the widget, { choice, changed }, or null
function noted(widget) {
    let found = null;
    Database.run(function(tx) {
        tx.executeSql(CREATE);
        const rows = tx.executeSql("SELECT choice, changed FROM widget_choice WHERE widget = ?", [widget]).rows;
        found = rows.length > 0 ? { choice: JSON.parse(rows.item(0).choice), changed: rows.item(0).changed } : null;
    });
    return found;
}

function forget(widget) {
    Database.run(function(tx) {
        tx.executeSql(CREATE);
        tx.executeSql("DELETE FROM widget_choice WHERE widget = ?", [widget]);
    });
}

// The choice of the widget changed last, or null
function latest() {
    let found = null;
    Database.run(function(tx) {
        tx.executeSql(CREATE);
        const rows = tx.executeSql("SELECT choice FROM widget_choice ORDER BY changed DESC LIMIT 1").rows;
        found = rows.length > 0 ? JSON.parse(rows.item(0).choice) : null;
    });
    return found;
}
