import QtQuick

import "LogLines.js" as Log

/**
 * Writes errors to the system log (Plasma: the journal), those of the database excepted, e.g.
 *     Immich Photo Widget: server (HTTP 503)
 * Kind and detail are the widget's own words: never a key, address, id, name or answer of the
 * server.
 */
QtObject {
    id: log

    // The widget tries again and again: the same line is written only once in this time, also
    // when something went well or failed differently in between.
    property int repeatAfter: 3600000
    // When each line was written last, e.g. { "…: server (HTTP 500)": 1798000000000 }
    property var _written: ({})

    // error: { kind, detail }
    function report(error) {
        Log.writeOnce(_written, Log.line(error.kind, error.detail), repeatAfter);
    }

    // Every line counts as new again, e.g. after other settings.
    function forget() {
        _written = {};
    }

    readonly property Lifetime _life: Lifetime {}

    // callback(error, result, more) that reports on the way
    function watch(callback) {
        return _life.bind(function(error, result, more) {
            if (error) {
                log.report(error);
            }
            callback(error, result, more);
        });
    }
}
