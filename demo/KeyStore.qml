import QtQuick

/** Stands in for the widget's KeyStore in the demo: KWallet is never asked, any key will do. */
QtObject {
    function load(server, callback) {
        callback(true, "demo");
    }

    function save(server, key, callback) {
        callback(true);
    }
}
