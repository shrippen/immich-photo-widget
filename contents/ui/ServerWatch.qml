import QtQuick

import "ErrorKinds.js" as Errors
import "ImmichApi.js" as API

/**
 * Asks the server about single photos for a PhotoFeed, one question at a time and without a word
 * in the error log: whether it is there at all, and whether kept photos are still shown there.
 * It also tells when a list keeps them waiting.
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
    // A list has been asked for and nothing has come back for a while.
    signal silent()

    readonly property int firstPause: 1000
    readonly property int longestPause: 30000
    // A server that accepts but says nothing is as good as away.
    readonly property int silentAfter: 5000
    // How often the same kept photos are asked about.
    readonly property int verifyEvery: 24 * 60 * 60 * 1000

    property bool _isAsking: false
    // Answers of an earlier configuration are dropped.
    property int _run: 0
    property var _unsure: []
    property double _verifiedAt: 0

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

    readonly property Timer _silence: Timer {
        interval: watch.silentAfter
        onTriggered: watch.silent()
    }

    function listAsked() {
        _silence.restart();
    }

    function listAnswered() {
        _silence.stop();
    }

    // The next pauses start short again.
    function restart() {
        _poll.interval = firstPause;
    }

    function reset() {
        _run++;
        _isAsking = false;
        _unsure = [];
        _verifiedAt = 0;
        _silence.stop();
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

    // Asks about these one after the other, at most once a day; gone(id) for each that is not
    // shown any more.
    function verify(assetIds, gone) {
        if (_unsure.length > 0 || Date.now() - _verifiedAt < verifyEvery) {
            return;
        }
        _verifiedAt = Date.now();
        _unsure = assetIds;
        _verifyNext(gone);
    }

    function _verifyNext(gone) {
        if (_unsure.length === 0) {
            return;
        }
        const run = _run;
        const id = _unsure[0];
        API.checkPhoto(server, key, id, _deadline.guard(function(err) {
            if (run !== watch._run) {
                return;
            }
            // Without the server or the key nothing is learned: the next list tries again.
            if (err && (Errors.isOutage(err.kind) || err.kind === Errors.ErrorKind.KEY)) {
                watch._unsure = [];
                watch._verifiedAt = 0;
                return;
            }
            watch._unsure = watch._unsure.slice(1);
            if (err && err.kind === Errors.ErrorKind.GONE) {
                gone(id);
            }
            watch._verifyNext(gone);
        }));
    }
}
