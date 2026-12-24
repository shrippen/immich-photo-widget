import QtQuick

import "ErrorKinds.js" as Errors
import "ImmichApi.js" as API

/**
 * Asks the server about single photos for a PhotoFeed, one question at a time and without a word
 * in the error log: whether it is there at all.
 *
 *   PhotoFeed ─► ServerWatch ─► ImmichApi, guarded by a Deadline
 */
QtObject {
    id: watch

    property string server: ""
    property string key: ""
    // Kept photos stand in for a list that is there: ask now and then, see `due`.
    property bool isPolling: false

    signal due()

    readonly property int firstPause: 1000
    readonly property int longestPause: 30000
    // A server that accepts but says nothing is as good as away.
    readonly property int silentAfter: 5000

    property bool _isAsking: false
    // Answers of an earlier configuration are dropped.
    property int _run: 0

    readonly property Deadline _deadline: Deadline {
        limit: watch.silentAfter
    }

    // A slideshow asks with every turn; this is for a paused one and the photo of the day.
    readonly property Timer _poll: Timer {
        interval: watch.firstPause
        repeat: true
        running: watch.isPolling
        onTriggered: {
            interval = Math.min(interval * 2, watch.longestPause);
            watch.due();
        }
    }

    // The next pauses start short again.
    function restart() {
        _poll.interval = firstPause;
    }

    function reset() {
        _run++;
        _isAsking = false;
        restart();
    }

    // callback(error) as of API.checkPhoto; not while a question is open.
    function ask(assetId, callback) {
        if (_isAsking) {
            return;
        }
        const run = _run;
        _isAsking = true;
        API.checkPhoto(server, key, assetId, _deadline.guard(function(err) {
            if (run !== watch._run) {
                return;
            }
            watch._isAsking = false;
            callback(err);
        }));
    }
}
