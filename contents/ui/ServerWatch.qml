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
    // How often a kept photo that is missing and still there is asked about again.
    readonly property int verifyEvery: 24 * 60 * 60 * 1000
    // So many failures in a row end a round.
    readonly property int maxFailures: 3

    property bool _isAsking: false
    // Answers of an earlier configuration are dropped.
    property int _run: 0
    // The kept photos still to ask about, the one asked about, and failures in a row.
    property var _unsure: []
    property string _askedNow: ""
    property int _failures: 0
    // When a photo was last found to be there, e.g. { "1a2b": 1798000000000 }, and which ones
    // got no clear answer.
    property var _foundAt: ({})
    property var _failed: ({})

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
        _askedNow = "";
        _foundAt = {};
        _failed = {};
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

    // Kept photos after a list: `listed` are those it names, `missing` those it does not. The
    // missing ones are asked about one after the other; gone(id) for each not shown any more. A
    // photo is asked again only a day later, or at once after a list has named it in between.
    function verify(missing, listed, gone) {
        listed.forEach(function(id) {
            delete watch._foundAt[id];
            delete watch._failed[id];
        });
        const now = Date.now();
        const due = missing.filter(function(id) {
            return id !== watch._askedNow && !(now - watch._foundAt[id] < watch.verifyEvery);
        });
        // Those left over from before come first, those that failed last.
        const left = _unsure.filter(function(id) { return due.includes(id); });
        const all = left.concat(due.filter(function(id) { return !left.includes(id); }));
        _unsure = all.filter(function(id) { return !watch._failed[id]; })
            .concat(all.filter(function(id) { return watch._failed[id]; }));

        if (_askedNow === "") {
            _failures = 0;
            _verifyNext(gone);
        }
    }

    function _verifyNext(gone) {
        if (_unsure.length === 0) {
            return;
        }
        const run = _run;
        const id = _unsure[0];
        _askedNow = id;
        API.checkPhoto(server, key, id, _deadline.guard(function(err) {
            if (run !== watch._run) {
                return;
            }
            watch._askedNow = "";
            if (watch._learn(id, err, gone)) {
                watch._verifyNext(gone);
            }
        }));
    }

    // False when the round ends: without the server or the key nothing more is learned, and what
    // was not asked waits for the next list.
    function _learn(id, err, gone) {
        const kind = err ? err.kind : Errors.ErrorKind.NONE;
        const isSlow = kind === Errors.ErrorKind.UNREACHABLE && err.detail === Errors.LogDetail.TIMEOUT;
        if (kind === Errors.ErrorKind.KEY || kind === Errors.ErrorKind.UNREACHABLE && !isSlow) {
            return false;
        }

        _unsure = _unsure.filter(function(other) { return other !== id; });
        if (kind === Errors.ErrorKind.SERVER || isSlow) {
            _failed[id] = true;
            return ++_failures < maxFailures;
        }
        _failures = 0;
        delete _failed[id];
        if (kind === Errors.ErrorKind.GONE) {
            gone(id);
        } else {
            _foundAt[id] = Date.now();
        }
        return true;
    }
}
