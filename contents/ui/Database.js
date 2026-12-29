.pragma library
.import QtQuick.LocalStorage 2.0 as LS
.import "LogLines.js" as Log

// The widget's database, kept by the program that runs it, e.g. plasmashell. All widgets of it
// share one.

const REPEAT_AFTER_MS = 3600000;
const written = {};

// Runs work(tx) as one transaction; false where the database is damaged or cannot be written,
// which goes to the system log.
// Qt does not tell when only the end of the transaction fails, e.g. on a full disk: true then.
function run(work) {
    try {
        const db = LS.LocalStorage.openDatabaseSync("ImmichPhotoWidget", "1.0", "Immich Photo Widget", 65536);
        db.transaction(work);
        return true;
    } catch (e) {
        // The database's own words name tables and columns, never what is in them, but perhaps its
        // folder, and that the user.
        Log.writeOnce(written, Log.line("database", e.message.replace(/\/.*/, "…")), REPEAT_AFTER_MS);
        return false;
    }
}
