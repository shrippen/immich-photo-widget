import QtQuick

/**
 * The only place that writes errors to the system log (Plasma: the journal), e.g.
 *     Immich Photo Widget: server (HTTP 503)
 * Kind and detail are the widget's own words: never a key, address, id, name or answer of the
 * server.
 */
QtObject {
    id: log

    readonly property string _name: "Immich Photo Widget"
    // The line written last: the widget tries again and again, the journal hears of it once.
    property string _last: ""

    // error: { kind, detail } or null after a request that went well
    function report(error) {
        if (!error) {
            _last = "";
            return;
        }

        const detail = error.detail ? " (" + error.detail + ")" : "";
        const line = _name + ": " + error.kind + detail;
        if (line === _last) {
            return;
        }
        _last = line;
        console.warn(line);
    }

    // callback(error, result) that reports on the way
    function watch(callback) {
        return function(error, result) {
            log.report(error);
            callback(error, result);
        };
    }
}
