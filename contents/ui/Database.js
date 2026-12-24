.pragma library
.import QtQuick.LocalStorage 2.0 as LS

// The widget's database, kept by the program that runs it, e.g. plasmashell. All widgets of it
// share one.

// Runs work(tx) as one transaction; false where the database is damaged or cannot be written.
function run(work) {
    try {
        const db = LS.LocalStorage.openDatabaseSync("ImmichPhotoWidget", "1.0", "Immich Photo Widget", 65536);
        db.transaction(work);
        return true;
    } catch (e) {
        return false;
    }
}
