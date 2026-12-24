import QtQuick

/** Stands in for the widget's KeyStore in the demo: KWallet is never asked, any key will do. */
QtObject {
    enum Change { SAME, OTHER }

    function load(server, callback) {
        callback(true, "demo");
    }

    // Nothing is stored, so no widget has a reason to drop its photos.
    function save(server, key, callback, isWanted = () => true) {
        if (isWanted()) {
            callback(true, KeyStore.Change.SAME);
        }
    }
}
