import QtQuick

import "ErrorKinds.js" as Errors
import "ImmichApi.js" as API

/**
 * Decides for a PhotoFeed when the kept photos stand in for the server's list, finds out when the
 * server is back and drops the kept ones it no longer shows. The feed does the rest: it shows
 * `keeper.standIn` while that is set.
 *
 *   PhotoFeed ─► PhotoStandIn ─► ImmichApi, ServerWatch
 *                     ├────────► PhotoKeeper
 *                     └────────► PhotoRecords, which learns what was kept
 */
QtObject {
    id: standby

    // How far a list that has arrived reaches: all photos there are, some of them, or some picked
    // by chance.
    enum Reach { Whole, Part, Chance }

    // As the feed has them.
    property string serverUrl: ""
    property string apiKey: ""
    property bool isUnwatched: false
    property bool isLoading: false
    property bool hasList: false
    property bool isListFailed: false
    property PhotoKeeper keeper: null
    property PhotoRecords records: null
    property ErrorLog log: null

    // The server answers again while kept photos stand in.
    signal answered()
    // No photo comes from the server; kind: ErrorKinds.js
    signal failed(string kind)

    property bool _isProbeDue: false
    // Answers of an earlier configuration are dropped.
    property int _run: 0

    readonly property ServerWatch _watch: ServerWatch {
        server: standby.serverUrl
        key: standby.apiKey
        // A list that failed has its own retry.
        isPolling: standby.keeper.standIn !== null && !standby.isListFailed
        onDue: standby.probe()
        // Nothing to show meanwhile: the kept photos; the request goes on.
        onSilent: {
            if (!standby.hasList && standby.keeper.standIn === null) {
                standby.use();
            }
        }
    }

    function reset() {
        _run++;
        _watch.reset();
    }

    function listAsked() {
        _watch.listAsked();
    }

    function listAnswered() {
        _watch.listAnswered();
    }

    // False when nothing is kept of this source.
    function use() {
        const kept = keeper.photos();
        if (kept.length === 0) {
            return false;
        }

        records.recall(kept);
        _watch.restart();
        keeper.standIn = kept;
        return true;
    }

    function loadPhoto(assetId, callback) {
        // The server is known to be away: show the kept one at once and ask meanwhile.
        const kept = keeper.standIn !== null ? keeper.copy(assetId) : "";
        if (kept !== "") {
            callback(null, kept);
            probe();
            return;
        }

        const run = _run;
        API.loadPhoto(serverUrl, apiKey, assetId, log.watch(function(err, dataUri) {
            const isCurrent = run === standby._run;
            if (!err) {
                standby.keeper.fetched(assetId);
            } else if (isCurrent && err.kind === Errors.ErrorKind.GONE) {
                standby.keeper.forget([assetId]);
            } else if (isCurrent && Errors.isOutage(err.kind)) {
                standby.suspect();
                const copy = standby.keeper.copy(assetId);
                if (copy !== "") {
                    callback(null, copy);
                    return;
                }
            }
            callback(err, dataUri);
        }));
    }

    // A photo did not come. It may be this one alone, so the kept ones stand in only when a
    // question about a photo that worked finds the server away, too.
    function suspect() {
        if (keeper.standIn !== null) {
            return;
        }
        const kept = keeper.photos();
        if (kept.length === 0) {
            return;
        }
        _watch.ask(keeper.shownId || kept[0].id, function(err) {
            if (err && Errors.isOutage(err.kind)) {
                standby._standFor(err.kind);
            }
        });
    }

    // Photos do not load although the list is there: the kept ones go on until the server is back.
    function _standFor(kind) {
        if (keeper.standIn !== null || !use()) {
            return;
        }
        failed(kind);
    }

    // Asks whether the server is back, without losing the place in the list.
    function probe() {
        if (!_canProbe()) {
            return;
        }
        if (isUnwatched) {
            _isProbeDue = true;
            return;
        }
        _askBack();
    }

    // Somebody looks again: the question that waited is asked. Does not look at isUnwatched,
    // which may not have followed the feed yet.
    function catchUp() {
        if (!_isProbeDue) {
            return;
        }
        _isProbeDue = false;
        if (_canProbe()) {
            _askBack();
        }
    }

    // A list on its way tells, too, and with it what has left.
    function _canProbe() {
        return !isLoading && keeper.standIn !== null && keeper.standIn.length > 0;
    }

    function _askBack() {
        _watch.ask(keeper.shownId || keeper.standIn[0].id, function(err) {
            if (standby.isLoading || standby.keeper.standIn === null || err && Errors.isOutage(err.kind)) {
                return;
            }
            // E.g. the key is refused now. A gone photo says nothing about the others.
            if (err && err.kind !== Errors.ErrorKind.GONE) {
                standby.keeper.standIn = null;
                standby.failed(err.kind);
                return;
            }
            standby.answered();
        });
    }

    // Kept photos the list does not name may be deleted, archived or locked by now.
    // listed: the ids it names; reach: PhotoStandIn.Whole, Part or Chance
    function checkList(listed, reach) {
        const named = new Set(listed);
        const missing = keeper.ids().filter(function(id) { return !named.has(id); });
        if (reach === PhotoStandIn.Whole) {
            if (missing.length > 0) {
                keeper.forget(missing);
            }
            return;
        }
        // A random list leaves photos out by chance: that it named one before says nothing.
        const back = reach === PhotoStandIn.Chance ? [] : listed;
        _watch.verify(missing, back, function(id) { standby.keeper.forget([id]); });
    }
}
