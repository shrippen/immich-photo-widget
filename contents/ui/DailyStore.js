.pragma library
.import "Database.js" as Database

// Remembers each widget's photo of the day over a restart.

const CREATE = "CREATE TABLE IF NOT EXISTS photo_of_day "
             + "(widget TEXT PRIMARY KEY, source TEXT NOT NULL, day TEXT NOT NULL, photo TEXT NOT NULL)";

// Stands in where the database fails, so the photo does not change with every look at the clock.
const unsaved = {};

// The rows, or null without a database.
function _query(sql, values) {
    let rows = null;
    Database.run(function(tx) {
        tx.executeSql(CREATE);
        rows = tx.executeSql(sql, values).rows;
    });
    return rows;
}

// The day a photo belongs to, e.g. "2026-12-23". Before the reset hour it is still yesterday.
function dayOf(date, resetHour) {
    const d = new Date(date);
    if (d.getHours() < resetHour) {
        d.setDate(d.getDate() - 1);
    }
    return Qt.formatDate(d, "yyyy-MM-dd");
}

function save(widget, source, day, photo) {
    unsaved[widget] = [source, day, photo].join("\n");
    _query("INSERT OR REPLACE INTO photo_of_day VALUES (?, ?, ?, ?)", [widget, source, day, photo]);
}

function forget(widget) {
    delete unsaved[widget];
    _query("DELETE FROM photo_of_day WHERE widget = ?", [widget]);
}

// The photo's id, or "" when this day or this source has none yet.
function load(widget, source, day) {
    const rows = _query("SELECT photo FROM photo_of_day WHERE widget = ? AND source = ? AND day = ?",
                        [widget, source, day]);
    if (rows === null) {
        const last = (unsaved[widget] || "").split("\n");
        return last[0] === source && last[1] === day ? last[2] : "";
    }
    return rows.length > 0 ? rows.item(0).photo : "";
}
