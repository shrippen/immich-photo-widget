import QtQuick

import "ErrorKinds.js" as Errors
import "ImmichApi.js" as API
import "PhotoSource.js" as Source

/**
 * The photos to show: loads them in batches, keeps the list fresh and tries again after an error.
 * Photos already loaded stay when the server is away, but not when their album was deleted.
 * Where the server cannot deliver, the photos kept from earlier stand in for its list.
 *
 *   server ──batches──► _all ─────────┬─without `hidden`──► photos
 *   database ──► PhotoKeeper.standIn ─┘
 */
QtObject {
    id: feed

    // What to load
    property string serverUrl: ""
    property string apiKey: ""
    property string kind: Source.Kind.RECENT
    property var ids: []
    property int count: 30
    property bool useAll: false
    property bool shuffle: false
    property int refreshSeconds: 300
    // A slideshow goes through the list; the photo of the day only picks from it.
    property bool keepsPlace: true
    // Ids of photos this widget never shows.
    property var hidden: []
    // Nobody looks: the timers' turns and the question whether the server is back wait, and each
    // one that came is made up once.
    property bool isUnwatched: false
    // Tells the kept photos of several widgets apart.
    property string widgetId: ""

    // What came of it
    readonly property var photos: _unhidden(_list)
    // There are photos, but each one is hidden.
    readonly property bool allHidden: !loading && _list.length > 0 && photos.length === 0
    // The source the photos are of; it lags behind chosenSource until the list is emptied.
    property string listSource: ""
    property bool loading: false
    property string error: Errors.ErrorKind.NONE
    // Why no photo can be shown although the list is there. Only the fader knows: it sets it.
    property string photoError: Errors.ErrorKind.NONE
    // There are no kept photos because of a new key; the message says so while the server is away.
    readonly property bool lostToNewKey: _keeper.lostToNewKey

    // A photo that failed in an outage is worth another try.
    signal photoDue()

    // The list had its turn, asked for anew or not: what is on screen may be gone at the server.
    signal refreshed()

    // From here on the oldest entries leave when new ones come.
    property int maxPhotos: 1000
    property int patience: 60000
    property int firstRetry: 7000
    readonly property int longestRetry: 300000

    property var _all: []
    readonly property var _list: _keeper.standIn || _all
    readonly property PhotoKeeper _keeper: PhotoKeeper {}
    // Which photos are favorites, e.g. { "1a2b": true }, and which are being changed.
    property var _favorites: ({})
    property var _changing: ({})
    // Counts the changes of marks, and at which one each photo changed last.
    property int _changes: 0
    property var _changedAt: ({})
    // What is told about photos, e.g. { "1a2b": { place: "Hamburg", … } }, and what is on its way.
    property var _infos: ({})
    property var _asked: ({})
    // Who waits for the faces of a photo, e.g. { "1a2b": [callback] }, and whether the key may
    // not read them; asked again with the next list, the key may have been given the right.
    property var _awaiting: ({})
    property string _faces: API.Faces.ASK
    // The photo asked about last, which is the one on screen; it can be in no list.
    property string _onScreen: ""
    property var _source: null
    property int _batches: 0
    property bool _trimmed: false
    // Due for a refresh, which waits for the end of the list.
    property bool _stale: false
    property var _again: null
    // A photo has already brought the next try forward, since the list last loaded.
    property bool _hurried: false
    property bool _isRetryDue: false
    property bool _isRefreshDue: false
    property bool _isLookDue: false
    property bool _isProbeDue: false
    // Answers of an earlier configuration are dropped.
    property int _run: 0

    // Names what to show, e.g. "https://photos.example.org album 1a2b"
    readonly property string chosenSource: [serverUrl, kind].concat(ids).join(" ")

    readonly property string _settings: JSON.stringify(
        [serverUrl, apiKey, kind, ids, count, useAll, shuffle])
    on_SettingsChanged: {
        // Other settings: the same failure is news again.
        _log.forget();
        Qt.callLater(reload);
    }

    readonly property Timer _retry: Timer {
        interval: feed.firstRetry
        onTriggered: {
            if (feed.isUnwatched) {
                feed._isRetryDue = true;
                return;
            }
            feed._tryAgain();
        }
    }

    readonly property Deadline _deadline: Deadline {
        limit: feed.patience
    }

    readonly property ErrorLog _log: ErrorLog {}

    readonly property Timer _refresh: Timer {
        interval: feed.refreshSeconds * 1000
        repeat: true
        running: feed._all.length > 0
        onTriggered: {
            if (feed.isUnwatched) {
                feed._isRefreshDue = true;
                return;
            }
            feed.refresh();
        }
    }

    readonly property ServerWatch _watch: ServerWatch {
        server: feed.serverUrl
        key: feed.apiKey
        // A list that failed has its own retry.
        isPolling: feed._keeper.standIn !== null && feed.error === Errors.ErrorKind.NONE
        onDue: feed._probe()
        // Nothing to show meanwhile: the kept photos; the request goes on.
        onSilent: {
            if (feed._all.length === 0 && feed._keeper.standIn === null) {
                feed._useKept();
            }
        }
    }

    // Asks again for the photo on screen after a look-up that failed; the pauses grow.
    readonly property Timer _lookAgain: Timer {
        interval: feed.firstRetry
        onTriggered: {
            if (feed.isUnwatched) {
                feed._isLookDue = true;
                return;
            }
            feed._tryLookAgain();
        }
    }

    onHiddenChanged: {
        _keeper.forget(Array.from(hidden));
        Qt.callLater(_fillUp);
    }

    function _unhidden(list) {
        return hidden.length === 0
            ? list : list.filter(function(p) { return !feed.hidden.includes(p.id); });
    }

    onIsUnwatchedChanged: {
        if (isUnwatched) {
            return;
        }
        if (_isRetryDue) {
            _isRetryDue = false;
            _tryAgain();
        }
        // Does nothing while the retry loads.
        if (_isRefreshDue) {
            _isRefreshDue = false;
            refresh();
        }
        if (_isLookDue) {
            _isLookDue = false;
            _tryLookAgain();
        }
        // Does nothing while a list is on its way: that one tells.
        if (_isProbeDue) {
            _isProbeDue = false;
            _probe();
        }
    }

    // Goes on loading while all photos loaded so far are hidden.
    function _fillUp() {
        if (loading || !_source || _all.length === 0 || _unhidden(_all).length > 0) {
            return;
        }
        if (Source.hasMore(_source)) {
            _load(_source, _append);
        }
    }

    function _missing() {
        if (serverUrl === "" || apiKey === "") {
            return Errors.ErrorKind.NOT_CONNECTED;
        }
        return ids.length === 0 ? Source.row(kind).missing : Errors.ErrorKind.NONE;
    }

    // The next one waits longer.
    function _tryAgain() {
        _retry.interval = Math.min(_retry.interval * 2, longestRetry);
        _again();
    }

    function _tryLookAgain() {
        _lookAgain.interval = Math.min(_lookAgain.interval * 2, longestRetry);
        lookUp(_onScreen);
    }

    // Starts over with the current settings.
    function reload() {
        _run++;
        _retry.stop();
        _retry.interval = firstRetry;
        _isRetryDue = false;
        _isRefreshDue = false;
        _isLookDue = false;
        _lookAgain.stop();
        _lookAgain.interval = firstRetry;
        _hurried = false;
        loading = false;
        photoError = Errors.ErrorKind.NONE;
        error = _missing();
        _favorites = {};
        _changing = {};
        _changedAt = {};
        _infos = {};
        _asked = {};
        _awaiting = {};
        _faces = API.Faces.ASK;
        _watch.reset();
        _all = [];
        _keeper.standIn = null;
        // After the photos: whoever finds the new source finds none of the old ones.
        listSource = chosenSource;
        _claimKept();
        if (error === Errors.ErrorKind.NONE) {
            _restart(null);
        }
    }

    // Also without a key: another or no address empties what was kept of the old one.
    function _claimKept() {
        if (serverUrl === "") {
            _keeper.release(widgetId);
            return;
        }
        _keeper.claim(widgetId, listSource);
        _keeper.forget(Array.from(hidden));
    }

    // A photo lost the connection too: its next return may bring the list forward again.
    onPhotoErrorChanged: {
        if (Errors.isOutage(photoError)) {
            _hurried = false;
        }
    }

    // Looks for new and archived photos. In the middle of a large library or of random photos
    // that would lose the place: there it waits for the end of the list.
    function refresh() {
        if (loading || !_source) {
            return;
        }
        // With nothing to show there is no place to lose.
        if (keepsPlace && photos.length > 0 && (_source.random || _batches > 1)) {
            _stale = true;
            // No list to tell whether the server is back: the photo finds out.
            if (Errors.isOutage(photoError)) {
                _probe();
                photoDue();
            }
            refreshed();
            return;
        }
        _restart(null);
    }

    // The slideshow has reached the last photo.
    function reachedEnd() {
        // Kept photos just start over.
        if (loading || !_source || _keeper.standIn !== null) {
            return;
        }
        // Random photos never end by themselves.
        if (Source.hasMore(_source) && !(_source.random && _stale)) {
            _load(_source, _append);
            return;
        }
        if (_trimmed || _stale) {
            _restart(photos[photos.length - 1]);
        }
    }

    function loadPhoto(assetId, callback) {
        // The server is known to be away: show the kept one at once and ask meanwhile.
        const kept = _keeper.standIn !== null ? _keeper.copy(assetId) : "";
        if (kept !== "") {
            callback(null, kept);
            _probe();
            return;
        }

        const run = _run;
        API.loadPhoto(serverUrl, apiKey, assetId, _log.watch(function(err, dataUri) {
            const isCurrent = run === feed._run;
            if (!err) {
                feed._keeper.fetched(assetId);
            } else if (isCurrent && err.kind === Errors.ErrorKind.GONE) {
                feed._keeper.forget([assetId]);
            } else if (isCurrent && Errors.isOutage(err.kind)) {
                feed._suspectAway();
                const copy = feed._keeper.copy(assetId);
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
    function _suspectAway() {
        if (_keeper.standIn !== null) {
            return;
        }
        const kept = _keeper.photos();
        if (kept.length === 0) {
            return;
        }
        _watch.ask(_keeper.shownId || kept[0].id, function(err) {
            if (err && Errors.isOutage(err.kind)) {
                feed._standFor(err.kind);
            }
        });
    }

    // Photos do not load although the list is there: the kept ones go on until the server is back.
    function _standFor(kind) {
        if (_keeper.standIn !== null || !_useKept()) {
            return;
        }
        photoError = kind;
    }

    // Whether kept photos stand in for the list: nothing to make a lasting choice from.
    function showsKept() {
        return _keeper.standIn !== null;
    }

    // False when nothing is kept of this source.
    function _useKept() {
        const kept = _keeper.photos();
        if (kept.length === 0) {
            return false;
        }

        // What is known from this run counts more than what was kept.
        const infos = Object.assign({}, _infos);
        kept.filter(function(p) { return p.info && !(p.id in infos); })
            .forEach(function(p) { infos[p.id] = p.info; });
        _infos = infos;
        _know(kept.filter(function(p) { return p.isFavorite !== null && !(p.id in feed._favorites); }));
        _watch.restart();
        _keeper.standIn = kept;
        return true;
    }

    // Asks whether the server is back, without losing the place in the list.
    function _probe() {
        // A list on its way tells, too, and with it what has left.
        if (loading || _keeper.standIn === null || _keeper.standIn.length === 0) {
            return;
        }
        if (isUnwatched) {
            _isProbeDue = true;
            return;
        }
        _watch.ask(_keeper.shownId || _keeper.standIn[0].id, function(err) {
            if (feed.loading || feed._keeper.standIn === null || err && Errors.isOutage(err.kind)) {
                return;
            }
            // E.g. the key is refused now. A gone photo says nothing about the others.
            if (err && err.kind !== Errors.ErrorKind.GONE) {
                feed._keeper.standIn = null;
                feed.photoError = err.kind;
                return;
            }
            feed._serverAnswers();
        });
    }

    // The list being there, its photos come back; else it need not wait for its next try.
    function _serverAnswers() {
        if (error === Errors.ErrorKind.NONE) {
            _endStandIn();
            photoDue();
            return;
        }
        _hurry();
    }

    function _endStandIn() {
        _leaveKept();
        photoError = Errors.ErrorKind.NONE;
    }

    // Back to the server's list. The photo on screen stays in it, so the slideshow does not jump.
    function _leaveKept() {
        const id = _keeper.shownId;
        const isKept = _keeper.standIn.some(function(p) { return p.id === id; });
        const isListed = _all.some(function(p) { return p.id === id; });
        if (keepsPlace && isKept && !isListed && !hidden.includes(id) && _all.length > 0) {
            _all = [{ id: id, isFavorite: isFavorite(id) }].concat(_all);
            // It may have been deleted while the server was away.
            checkPhoto(id, function(err) {
                if (err && err.kind === Errors.ErrorKind.GONE) {
                    feed.drop(id);
                }
            });
        }
        _keeper.standIn = null;
    }

    // A small picture of the photo, for the strip of the large view. Not logged: a missing one
    // only leaves its tile without.
    function loadSmall(assetId, callback) {
        API.loadCover(serverUrl, apiKey, assetId, _deadline.guard(callback));
    }

    // This photo is about to leave the list because the server no longer shows it.
    signal dropped(string assetId)

    // The key has just been read from the wallet, also when it is the same.
    function keyLoaded(key) {
        // First: with a new key, nothing kept under the old one may be left to show.
        _keeper.keyLoaded(widgetId, serverUrl);
        apiKey = key;
    }

    // Takes a photo the server no longer shows out of a list that was not asked for anew.
    function drop(assetId) {
        dropped(assetId);
        _keeper.forget([assetId]);
        // Only kept photos on screen so far: the list is not empty, it is not there.
        if (_keeper.standIn !== null && _all.length === 0) {
            return;
        }
        const left = _all.filter(function(p) { return p.id !== assetId; });
        // Nothing left: said and tried again as for an empty list.
        if (left.length === 0) {
            _replace(left, null);
            return;
        }
        _all = left;
        _fillUp();
    }

    // callback(error): GONE when the photo was deleted or archived.
    function checkPhoto(assetId, callback) {
        const run = _run;
        API.checkPhoto(serverUrl, apiKey, assetId, _log.watch(function(err) {
            if (run === feed._run && err && err.kind === Errors.ErrorKind.GONE) {
                feed._keeper.forget([assetId]);
            }
            callback(err);
        }));
    }

    // A photo is on screen: it is kept. Unless it is a kept one, the server is back, so a list that
    // could not reach it need not wait. Only once until the list has loaded: where just the list
    // fails, every photo would ask for it.
    // A list the server answers with an error keeps its pace.
    function photoArrived(assetId, dataUri) {
        const isCopy = !hidden.includes(assetId) && _keeper.show({
            widget: widgetId,
            source: listSource,
            server: serverUrl,
            id: assetId,
            uri: dataUri,
            info: info(assetId),
            favorite: assetId in _favorites ? _favorites[assetId] : null
        });
        if (isCopy) {
            return;
        }
        if (_keeper.standIn !== null && error === Errors.ErrorKind.NONE) {
            _endStandIn();
        }
        photoError = Errors.ErrorKind.NONE;
        _hurry();
    }

    function _hurry() {
        if (_hurried || error !== Errors.ErrorKind.UNREACHABLE || !_retry.running) {
            return;
        }
        _hurried = true;
        _retry.stop();
        _tryAgain();
    }

    // For a photo that fails without an answer of the server, e.g. a picture that cannot be read.
    function reportPhoto(error) {
        _log.report(error);
        // The view waited too long, so no answer will tell.
        if (error.kind === Errors.ErrorKind.UNREACHABLE) {
            _suspectAway();
        }
    }

    function isFavorite(assetId) {
        return _favorites[assetId] === true;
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

    // callback(faces), once, as soon as the photo was looked up, see Framing.
    function askFaces(assetId, callback) {
        // Without faces their request failed or was refused, or the photo was kept before there were
        // any: ask anew, but not a server that is away, nor while the key may not read them.
        const known = _infos[assetId];
        if (known && (known.faces || _keeper.standIn !== null || _faces === API.Faces.SKIP)) {
            callback(known.faces || []);
            return;
        }
        _awaiting[assetId] = (_awaiting[assetId] || []).concat([callback]);
        _ask(assetId);
    }

    // Where the look-up failed, the kept photo may still know them.
    function _tellFaces(assetId) {
        const known = _infos[assetId] || _keeper.info(assetId);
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
        API.readPhoto(serverUrl, apiKey, assetId, _faces, _deadline.guard(_log.watch(function(err, photo) {
            if (run !== feed._run) {
                return;
            }
            delete feed._asked[assetId];
            if (err) {
                if (err.kind === Errors.ErrorKind.GONE) {
                    feed._keeper.forget([assetId]);
                }
                if (assetId === feed._onScreen) {
                    feed._lookAgain.start();
                }
                feed._tellFaces(assetId);
                return;
            }
            // Another photo's answer says nothing about the one on screen.
            if (assetId === feed._onScreen) {
                feed._lookAgain.stop();
                feed._lookAgain.interval = feed.firstRetry;
            }
            const infos = Object.assign({}, feed._infos);
            infos[assetId] = photo.info;
            feed._infos = infos;
            // Changed meanwhile, running or done, or told by a list: this answer is older.
            if (!feed._changing[assetId] && !(assetId in feed._favorites)) {
                feed._know([{ id: assetId, isFavorite: photo.isFavorite }]);
            }
            feed._keeper.tell(assetId, photo.info, feed.isFavorite(assetId));
            if (photo.refusedFaces) {
                feed._faces = API.Faces.SKIP;
            }
            feed._tellFaces(assetId);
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
        API.setFavorite(serverUrl, apiKey, assetId, mark, _deadline.guard(_log.watch(function(err) {
            if (run !== feed._run) {
                return;
            }
            delete feed._changing[assetId];
            // A list asked for while the server was at it may show either.
            feed._stamp(assetId);
            if (err) {
                feed._know([{ id: assetId, isFavorite: was }]);
            } else {
                feed._keeper.tell(assetId, null, !was);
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

    // Keeps marks and details of the list and of the photo on screen, not of all photos ever
    // loaded. Both go together: lookUp() asks again for a photo without details.
    function _forgetMarks() {
        const kept = _all.map(function(p) { return p.id; }).concat([_onScreen]);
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
    }

    // From the top. The photo on screen, if given, stays in front, so it is not cut short.
    function _restart(current) {
        const source = Source.open({
            server: serverUrl,
            key: apiKey,
            kind: kind,
            ids: ids,
            count: useAll ? null : count,
            shuffle: shuffle
        });
        _load(source, function(batch) {
            _source = source;
            _batches = 1;
            _trimmed = false;
            _stale = false;
            _replace(batch, current);
            _fillUp();
            refreshed();
        });
    }

    function _load(source, accept) {
        const run = _run;
        const asked = _changes;
        // This is the next try.
        _retry.stop();
        _isRetryDue = false;
        loading = true;
        _watch.listAsked();
        Source.nextBatch(source, _deadline.guard(function(err, batch) {
            if (run !== _run) {
                return;
            }
            loading = false;
            _watch.listAnswered();
            if (err) {
                _log.report(err);
                Source.cancel(source);
                error = err.kind;
                _again = function() { _load(source, accept); };
                // Nothing to show yet: the kept photos stand in. A refused key shows none.
                if (!Errors.isOutage(error)) {
                    _keeper.standIn = null;
                } else if (_all.length === 0 && _keeper.standIn === null) {
                    _useKept();
                }
                if (error === Errors.ErrorKind.GONE) {
                    _keeper.release(widgetId);
                    _all = [];
                    _again = function() { _restart(null); };
                }
                _retry.start();
                return;
            }
            error = Errors.ErrorKind.NONE;
            _faces = API.Faces.ASK;
            _retry.interval = firstRetry;
            _hurried = false;
            // A change counts more than a list that was asked for before.
            _know(batch.filter(function(p) {
                return !feed._changing[p.id] && !(feed._changedAt[p.id] > asked);
            }));
            accept(batch);
            if (_keeper.standIn !== null) {
                _leaveKept();
            }
            _forgetMarks();
            _keeper.listed(serverUrl, listSource, _unhidden(batch).map(function(p) { return p.id; }));
            _checkKept(source, batch);
            _endOutage();
            // The server is there: a photo on screen that could not be looked up can be now.
            lookUp(_onScreen);
        }));
    }

    // Kept photos the list does not name may be deleted, archived or locked by now.
    function _checkKept(source, batch) {
        // A list read in several batches has named them all; else only this batch counts, not
        // the photo on screen kept in front of it.
        const listed = (_batches > 1 ? _all : batch).map(function(p) { return p.id; });
        const named = new Set(listed);
        const missing = _keeper.ids().filter(function(id) { return !named.has(id); });
        if (Source.isComplete(source) && !_trimmed) {
            if (missing.length > 0) {
                _keeper.forget(missing);
            }
            return;
        }
        // A random list leaves photos out by chance: that it named one before says nothing.
        const back = source.random ? [] : listed;
        _watch.verify(missing, back, function(id) { feed._keeper.forget([id]); });
    }

    // The list is back, so what kept a photo from showing is over too.
    function _endOutage() {
        if (!Errors.isOutage(photoError)) {
            return;
        }
        photoError = Errors.ErrorKind.NONE;
        photoDue();
    }

    function _idList(list) {
        return list.map(function(p) { return p.id; }).sort().join();
    }

    function _replace(batch, current) {
        if (batch.length === 0) {
            error = Errors.ErrorKind.EMPTY;
            _keeper.release(widgetId);
            _all = [];
            _again = function() { _restart(null); };
            _retry.interval = longestRetry;
            _retry.start();
            return;
        }
        // Unchanged: keep the list, a shuffled one would only change its order.
        if (_idList(batch) === _idList(_all)) {
            return;
        }
        if (!current) {
            _all = batch;
            return;
        }
        _all = [current].concat(batch.filter(function(p) { return p.id !== current.id; }));
    }

    function _append(batch) {
        const known = new Set(_all.map(function(p) { return p.id; }));
        const added = batch.filter(function(p) { return !known.has(p.id); });
        // Also a part with nothing new was read: from now on the whole list counts, see _checkKept.
        _batches++;
        if (added.length === 0) {
            return;
        }
        const all = _all.concat(added);
        // The new ones stay, however many: they were not shown yet. So does the one on screen.
        const kept = Math.max(maxPhotos, added.length + 1);
        _trimmed = _trimmed || all.length > kept;
        _all = all.slice(-kept);
        // Only after new photos: random ones that are all known would be asked for forever.
        _fillUp();
    }
}
