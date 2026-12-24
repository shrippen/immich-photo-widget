import QtQuick

import "ErrorKinds.js" as Errors
import "ImmichApi.js" as API

/**
 * What is known about the photos of a PhotoFeed: their hearts, the changes of them on their way,
 * and what is told about them (date, place, people, faces). The feed tells what it has loaded;
 * the rest is asked photo by photo, and again after a failure for the one on screen.
 *
 *   PhotoFeed ─► PhotoRecords ─► ImmichApi
 *                     └────────► PhotoKeeper, which keeps what was learned
 */
QtObject {
    id: records

    // As the feed has them.
    property string serverUrl: ""
    property string apiKey: ""
    property bool isUnwatched: false
    property int firstRetry: 7000
    property int longestRetry: 300000
    property PhotoKeeper keeper: null
    property ErrorLog log: null
    property Deadline deadline: null

    // Which photos are favorites, e.g. { "1a2b": true }, and which are being changed.
    property var _favorites: ({})
    property var _changing: ({})
    // Counts the changes of marks, and at which one each photo changed last.
    property int _changes: 0
    property var _changedAt: ({})
    // What is told about photos, e.g. { "1a2b": { place: "Hamburg", … } }, and what is on its way.
    property var _infos: ({})
    property var _asked: ({})
    // The picture of each photo as a list or a look-up last named it, see ImmichApi._infoOf.
    property var _hashes: ({})
    // Who waits for the faces of a photo, e.g. { "1a2b": [callback] }, and whether the key may
    // not read them; asked again with the next list, the key may have been given the right.
    property var _awaiting: ({})
    property string _faces: API.Faces.ASK
    // The photo asked about last, which is the one on screen; it can be in no list.
    property string _onScreen: ""
    property bool _isLookDue: false
    // Answers of an earlier configuration are dropped.
    property int _run: 0

    // Asks again for the photo on screen after a look-up that failed; the pauses grow.
    readonly property Timer _lookAgain: Timer {
        interval: records.firstRetry
        onTriggered: {
            if (records.isUnwatched) {
                records._isLookDue = true;
                return;
            }
            records._tryLookAgain();
        }
    }

    function _tryLookAgain() {
        _lookAgain.interval = Math.min(_lookAgain.interval * 2, longestRetry);
        lookUp(_onScreen);
    }

    // Somebody looks again: the turn that waited is made up.
    function catchUp() {
        if (_isLookDue) {
            _isLookDue = false;
            _tryLookAgain();
        }
    }

    // Other settings: nothing known holds.
    function reset() {
        _run++;
        _isLookDue = false;
        _lookAgain.stop();
        _lookAgain.interval = firstRetry;
        _favorites = {};
        _changing = {};
        _changedAt = {};
        _infos = {};
        _asked = {};
        _hashes = {};
        _awaiting = {};
        _faces = API.Faces.ASK;
    }

    // To note before a list is asked for, see listArrived.
    function changeCount() {
        return _changes;
    }

    // A list has arrived; `since` is the changeCount() of when it was asked for.
    function listArrived(list, since) {
        _faces = API.Faces.ASK;
        _noteHashes(list);
        // A change counts more than a list that was asked for before.
        _know(list.filter(function(p) {
            return !records._changing[p.id] && !(records._changedAt[p.id] > since);
        }));
    }

    function _noteHashes(list) {
        list.filter(function(p) { return p.thumbhash; })
            .forEach(function(p) { records._hashes[p.id] = p.thumbhash; });
        dropOutdated();
    }

    // Edited in Immich since it was told about, e.g. cut to other faces: to be asked anew.
    function dropOutdated() {
        const outdated = Object.keys(_infos).filter(function(id) {
            return id in records._hashes && records._infos[id].thumbhash !== records._hashes[id];
        });
        if (outdated.length === 0) {
            return;
        }
        const infos = Object.assign({}, _infos);
        outdated.forEach(function(id) { delete infos[id]; });
        _infos = infos;
    }

    // Kept photos stand in. What is known from this run counts more than what was kept, unless
    // it is of another picture than the kept one.
    function recall(kept) {
        const infos = Object.assign({}, _infos);
        kept.filter(function(p) {
            return p.info && (!(p.id in infos) || infos[p.id].thumbhash !== p.info.thumbhash);
        })
            .forEach(function(p) { infos[p.id] = p.info; });
        _infos = infos;
        _know(kept.filter(function(p) { return p.isFavorite !== null && !(p.id in records._favorites); }));
    }

    function isFavorite(assetId) {
        return _favorites[assetId] === true;
    }

    // As isFavorite, but null while unknown.
    function heart(assetId) {
        return assetId in _favorites ? _favorites[assetId] : null;
    }

    // Of the picture on the server, "" while unknown.
    function thumbhash(assetId) {
        return _hashes[assetId] || "";
    }

    // Date, place and people of a photo, or null while unknown.
    function info(assetId) {
        return _infos[assetId] || null;
    }

    // For the photo on screen: its details stay, and are asked again after a failure.
    function lookUp(assetId) {
        _onScreen = assetId;
        askAbout(assetId);
    }

    // E.g. when the server is there again.
    function lookUpOnScreen() {
        lookUp(_onScreen);
    }

    // callback(faces), once, as soon as the photo was looked up, see Framing.
    function askFaces(assetId, callback) {
        // Without faces their request failed or was refused, or the photo was kept before there were
        // any: ask anew, but not a server that is away, nor while the key may not read them.
        const known = _infos[assetId];
        if (known && (known.faces || keeper.standIn !== null || _faces === API.Faces.SKIP)) {
            callback(known.faces || []);
            return;
        }
        _awaiting[assetId] = (_awaiting[assetId] || []).concat([callback]);
        _ask(assetId);
    }

    // Where the look-up failed, the kept photo may still know them.
    function _tellFaces(assetId) {
        const known = _infos[assetId] || keeper.info(assetId);
        const faces = known && known.faces || [];
        const waiting = _awaiting[assetId] || [];
        delete _awaiting[assetId];
        waiting.forEach(function(callback) { callback(faces); });
    }

    // Asks once per photo for what the lists do not tell, and for the heart of a photo no list
    // has told about, e.g. the photo of the day from an older list. On its own for a photo
    // beside the one on screen, e.g. a tile of the strip: its details may be forgotten again.
    function askAbout(assetId) {
        if (assetId === "" || assetId in _infos) {
            return;
        }
        _ask(assetId);
    }

    function _ask(assetId) {
        if (_asked[assetId]) {
            return;
        }
        const run = _run;
        _asked[assetId] = true;
        API.readPhoto(serverUrl, apiKey, assetId, _faces, deadline.guard(log.watch(function(err, photo) {
            if (run !== records._run) {
                return;
            }
            delete records._asked[assetId];
            if (err) {
                if (err.kind === Errors.ErrorKind.GONE) {
                    records.keeper.forget([assetId]);
                }
                if (assetId === records._onScreen) {
                    records._lookAgain.start();
                }
                records._tellFaces(assetId);
                return;
            }
            // Another photo's answer says nothing about the one on screen.
            if (assetId === records._onScreen) {
                records._lookAgain.stop();
                records._lookAgain.interval = records.firstRetry;
            }
            const infos = Object.assign({}, records._infos);
            infos[assetId] = photo.info;
            records._infos = infos;
            records._hashes[assetId] = photo.info.thumbhash;
            // Changed meanwhile, running or done, or told by a list: this answer is older.
            if (!records._changing[assetId] && !(assetId in records._favorites)) {
                records._know([{ id: assetId, isFavorite: photo.isFavorite }]);
            }
            records.keeper.tell(assetId, photo.info, records.isFavorite(assetId));
            if (photo.refusedFaces) {
                records._faces = API.Faces.SKIP;
            }
            records._tellFaces(assetId);
        })));
    }

    // Switches at once and back when the server says no. callback(error)
    function toggleFavorite(assetId, callback) {
        if (_changing[assetId]) {
            return;
        }
        const run = _run;
        const was = isFavorite(assetId);
        const mark = was ? API.Favorite.NO : API.Favorite.YES;
        _changing[assetId] = true;
        _stamp(assetId);
        _know([{ id: assetId, isFavorite: !was }]);
        API.setFavorite(serverUrl, apiKey, assetId, mark, deadline.guard(log.watch(function(err) {
            if (run !== records._run) {
                return;
            }
            delete records._changing[assetId];
            // A list asked for while the server was at it may show either.
            records._stamp(assetId);
            if (err) {
                records._know([{ id: assetId, isFavorite: was }]);
            } else {
                records.keeper.tell(assetId, null, !was);
            }
            callback(err);
        })));
    }

    function _stamp(assetId) {
        _changedAt[assetId] = ++_changes;
    }

    function _know(list) {
        const known = Object.assign({}, _favorites);
        list.forEach(function(p) { known[p.id] = p.isFavorite === true; });
        _favorites = known;
    }

    // Keeps marks and details of these photos and of the one on screen, not of all photos ever
    // loaded. Both go together: lookUp() asks again for a photo without details.
    function keepOnly(assetIds) {
        const kept = assetIds.concat([_onScreen]);
        const only = function(known) {
            const found = {};
            kept.forEach(function(id) {
                if (id in known) {
                    found[id] = known[id];
                }
            });
            return found;
        };
        _favorites = only(_favorites);
        _infos = only(_infos);
        _hashes = only(_hashes);
    }
}
