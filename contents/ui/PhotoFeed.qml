import QtQuick

import "ErrorKinds.js" as Errors
import "ImmichApi.js" as API
import "Period.js" as Period
import "PhotoSource.js" as Source
import "SourceMix.js" as Mix

/**
 * The photos to show: loads them in batches, keeps the list fresh and tries again after an error.
 * Photos already loaded stay when the server is away, but not when their album was deleted.
 * Where the server cannot deliver, the photos kept from earlier stand in for its list, see
 * PhotoStandIn. What is known about single photos is in PhotoRecords.
 *
 *   server ──batches──► _all ─────────┬─without `hidden`──► photos
 *   database ──► PhotoKeeper.standIn ─┘
 */
QtObject {
    id: feed

    // What to load
    property string serverUrl: ""
    property string apiKey: ""
    // One source or several, e.g. "recent album", see SourceMix
    property string kind: Source.Kind.RECENT
    property var ids: []
    property int count: 30
    property bool useAll: false
    property bool shuffle: false
    // Limits by the time a photo was taken, see Period.js
    property string period: "all"
    property bool inSeason: false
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
    // How long a photo of a mix waits to hear whether it may still be shown, in ms
    property int checkWait: 3000

    // What came of it
    readonly property var photos: _unhidden(_list)
    // There are photos, but each one is hidden.
    readonly property bool allHidden: !loading && _list.length > 0 && photos.length === 0
    // The source the photos are of; it lags behind chosenSource until the list is emptied.
    property string listSource: ""
    // The word of one's own that is searched for, "" without one
    readonly property string word: Mix.wordOf(ids)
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
    readonly property PhotoRecords _records: PhotoRecords {
        serverUrl: feed.serverUrl
        apiKey: feed.apiKey
        isUnwatched: feed.isUnwatched
        firstRetry: feed.firstRetry
        longestRetry: feed.longestRetry
        keeper: feed._keeper
        log: feed._log
        deadline: feed._deadline
    }
    readonly property PhotoStandIn _standIn: PhotoStandIn {
        serverUrl: feed.serverUrl
        apiKey: feed.apiKey
        isUnwatched: feed.isUnwatched
        isLoading: feed.loading
        hasList: feed._all.length > 0
        isListFailed: feed.error !== Errors.ErrorKind.NONE
        keeper: feed._keeper
        records: feed._records
        log: feed._log
        onAnswered: feed._serverAnswers()
        onFailed: kind => feed.photoError = kind
    }
    readonly property NewPhotos _news: NewPhotos {}
    readonly property MemoryDay _memory: MemoryDay {
        source: feed._source
        onLooked: feed.isOutdated()
    }
    property var _source: null
    readonly property AskOnce _askOnce: AskOnce {}
    // The source of the question asked at once: its answer is no regular list.
    property var _question: null
    property int _batches: 0
    property bool _trimmed: false
    // Due for a refresh, which waits for the end of the list.
    property bool _stale: false
    property var _again: null
    // A photo has already brought the next try forward, since the list last loaded.
    property bool _hurried: false
    property bool _isRetryDue: false
    property bool _isRefreshDue: false
    // Answers of an earlier configuration are dropped.
    property int _run: 0
    // The next round of a mix, asked for a moment later: its front ids, and the run it is of
    property var _front: []
    property int _roundRun: 0

    // Names what to show, e.g. "https://photos.example.org album 1a2b"
    readonly property string chosenSource: [serverUrl, kind].concat(ids, _limits).join(" ")
    readonly property var _limits: (period === "all" ? [] : [period]).concat(inSeason ? ["season"] : [])

    readonly property string _settings: JSON.stringify(
        [serverUrl, apiKey, kind, ids, count, useAll, shuffle, period, inSeason])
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

    onPhotosChanged: _askOnce.see(photos)

    onHiddenChanged: {
        _askOnce.hide(hidden);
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
        // A day that began meanwhile; before refresh(), which does nothing while this loads.
        isOutdated();
        // Does nothing while the retry loads.
        if (_isRefreshDue) {
            _isRefreshDue = false;
            refresh();
        }
        _records.catchUp();
        // Does nothing while a list is on its way: that one tells.
        _standIn.catchUp();
    }

    // No photo is left to show, e.g. all hidden or gone from Immich: the next part of the list,
    // else it is asked for anew. A list that failed waits for its retry.
    function _fillUp() {
        if (loading || _retry.running || !_source || _unhidden(_all).length > 0) {
            return;
        }
        if (Mix.hasMore(_source)) {
            _load(_source, _append);
            return;
        }
        _askAnew();
    }

    // At once; an answer with nothing new is said as "all hidden" or "empty", with the usual pauses.
    function _askAnew() {
        if (_askOnce.take()) {
            _question = _restart(null);
        } else if (_all.length === 0) {
            _replace([], null);
        }
    }

    function _missing() {
        if (serverUrl === "" || apiKey === "") {
            return Errors.ErrorKind.NOT_CONNECTED;
        }
        return Mix.missing(kind, ids);
    }

    // The next one waits longer.
    function _tryAgain() {
        _retry.interval = Math.min(_retry.interval * 2, longestRetry);
        _again();
    }

    // Starts over with the current settings.
    function reload() {
        _run++;
        _records.reset();
        _news.forget();
        _retry.stop();
        _retry.interval = firstRetry;
        _isRetryDue = false;
        _isRefreshDue = false;
        _hurried = false;
        loading = false;
        photoError = Errors.ErrorKind.NONE;
        error = _missing();
        _standIn.reset();
        // Nothing of the old source is asked for again, e.g. where no album is chosen now.
        _source = null;
        _all = [];
        _keeper.standIn = null;
        _askOnce.reset();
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
        if (keepsPlace && photos.length > 0 && Mix.isUnderWay(_source, _batches)) {
            _stale = true;
            Mix.lookForNew(_source);
            // No list to tell whether the server is back: the photo finds out.
            if (Errors.isOutage(photoError)) {
                _standIn.probe();
                photoDue();
            }
            refreshed();
            return;
        }
        _restart(null);
    }

    // Whether the list is of an earlier day; then today's is asked for, unless it is on its way
    // or nobody looks.
    function isOutdated() {
        if (!_memory.isPast()) {
            return false;
        }
        if (!loading && !_retry.running && !isUnwatched) {
            _restart(null);
        }
        return true;
    }

    // The slideshow has reached the last photo. shown: the ids on screen, which stay in front of
    // a list begun anew; without them the last photo does.
    function reachedEnd(shown) {
        // Kept photos just start over.
        if (loading || !_source || _keeper.standIn !== null) {
            return;
        }
        const front = shown || photos.slice(-1).map(function(p) { return p.id; });
        // A mix goes round after round, each in place of the last.
        if (Mix.isMix(_source)) {
            if (_stale) {
                Mix.renew(_source);
            }
            // Later: a mix may answer at once, while "photos" is still being worked out.
            loading = true;
            _front = front;
            _roundRun = _run;
            Qt.callLater(_loadRound);
            return;
        }
        // Random photos never end by themselves.
        if (Mix.hasMore(_source) && !(_source.random && _stale)) {
            _load(_source, _append);
            return;
        }
        if (_trimmed || _stale) {
            _restart(photos.filter(function(p) { return front.includes(p.id); }));
        }
    }

    function _loadRound() {
        // Started over meanwhile
        if (_roundRun !== _run) {
            return;
        }
        const front = _front;
        _load(_source, function(batch) { feed._nextRound(batch, front); });
    }

    // From the server, or the kept one where that is away. callback(error, dataUri, thumbhash): the
    // hash is noted now, a list may name another before the picture shows. In a mix, and for a new
    // one, never for a photo the server no longer shows: that one is taken out, see drop().
    function loadPhoto(assetId, callback) {
        const thumbhash = _records.thumbhash(assetId);
        const show = function(err, dataUri) { callback(err, dataUri, thumbhash); };
        // Kept photos stand in: there is no server to ask. A single source lists anew often, but
        // what is new may come in between without being listed.
        const isAsked = _source !== null && _keeper.standIn === null
                        && (Mix.isMix(_source) || _news.newOnes().includes(assetId));
        _standIn.loadPhoto(assetId, isAsked ? _ifShown(assetId, show) : show);
    }

    // callback(error, dataUri), held back until the server has said whether the photo may still be
    // shown. Only a clear no counts: another answer, or none in time, shows it, and a later no takes
    // it out all the same. It is always called, once: the views drop what they no longer wait for.
    function _ifShown(assetId, callback) {
        const run = _run;
        let picture = null;
        let isShown = null;
        let isAnswered = false;
        const answer = function(err, dataUri) {
            if (!isAnswered) {
                isAnswered = true;
                callback(err, dataUri);
            }
        };
        const settle = function(mayShow) {
            if (run !== feed._run || isShown !== null && mayShow) {
                return;
            }
            isShown = mayShow;
            if (!mayShow) {
                feed.drop(assetId);
                // Still waited for where the list without it has not moved the view on.
                answer({ kind: Errors.ErrorKind.GONE, isDropped: true }, "");
            } else if (picture !== null) {
                answer(picture.err, picture.dataUri);
            }
        };
        checkPhoto(assetId, function(err) { settle(!err || err.kind !== Errors.ErrorKind.GONE); });
        _deadline.later(checkWait, function() { settle(true); });
        return function(err, dataUri) {
            picture = { err: err, dataUri: dataUri };
            if (isShown) {
                answer(err, dataUri);
            }
        };
    }

    // Whether kept photos stand in for the list: nothing to make a lasting choice from.
    function showsKept() {
        return _keeper.standIn !== null;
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
        // No list comes to tell which of the kept details are of an earlier picture.
        _records.dropOutdated();
        _records.lookUpOnScreen();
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
        _news.drop(assetId);
        if (_source) {
            Mix.drop(_source, assetId);
        }
        // Only kept photos on screen so far: the list is not empty, it is not there.
        if (_keeper.standIn !== null && _all.length === 0) {
            return;
        }
        _all = _all.filter(function(p) { return p.id !== assetId; });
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
    function photoArrived(assetId, dataUri, thumbhash) {
        const isCopy = !hidden.includes(assetId) && _keeper.show({
            widget: widgetId,
            source: listSource,
            server: serverUrl,
            id: assetId,
            uri: dataUri,
            // Without isMemory, which holds for today only.
            info: _records.info(assetId),
            // No list names this photo, e.g. an older photo of the day: its look-up tells.
            thumbhash: thumbhash || _records.thumbhash(assetId),
            favorite: _records.heart(assetId)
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
            _standIn.suspect();
        }
    }

    // Hearts and details of photos, see PhotoRecords.
    function isFavorite(assetId) {
        return _records.isFavorite(assetId);
    }

    // The ids of all which are new in a shared album
    function newOnes() {
        return _news.newOnes(hidden);
    }

    // How many other photos come before the same new one returns
    readonly property int apart: _news.apart

    // The new photo to show before the list goes on, "" for none; not one of `barred`. None
    // while the kept photos stand in.
    function interlude(barred) {
        return _keeper.standIn === null ? _news.nextInterlude(photos.length, barred.concat(hidden)) : "";
    }

    // These are on screen now.
    function sawPhotos(ids) {
        _news.count(ids);
    }

    // With isMemory where today remembers the photo, isNew where it is new, and the album it came from.
    function info(assetId) {
        const known = _records.info(assetId);
        const listed = known ? _all.find(function(p) { return p.id === assetId; }) : undefined;
        const placed = listed && listed.album ? Object.assign({ album: listed.album }, known) : known;
        return _news.mark(_memory.mark(placed, assetId), assetId);
    }

    function lookUp(assetId) {
        _records.lookUp(assetId);
    }

    function askAbout(assetId) {
        _records.askAbout(assetId);
    }

    function askFaces(assetId, callback) {
        _records.askFaces(assetId, callback);
    }

    function toggleFavorite(assetId, callback) {
        _records.toggleFavorite(assetId, callback);
    }

    // From the top. The photos on screen, if given, stay in front, so they are not cut short.
    function _restart(current) {
        const source = Mix.open({
            server: serverUrl,
            key: apiKey,
            kind: kind,
            ids: ids,
            count: useAll ? null : count,
            shuffle: shuffle,
            hidden: hidden,
            period: period,
            inSeason: inSeason,
            seed: widgetId,
            guard: function(callback) { return feed._deadline.guard(callback); },
            later: function(ms, callback) { feed._deadline.later(ms, callback); },
            retryMs: longestRetry,
            news: _news
        });
        _load(source, function(batch) {
            _memory.look();
            _source = source;
            _batches = 1;
            _trimmed = false;
            _stale = false;
            if (source !== _question) {
                _askOnce.renew();
            }
            _replace(batch, current);
            _fillUp();
            refreshed();
        });
        return source;
    }

    function _load(source, accept) {
        const run = _run;
        const asked = _records.changeCount();
        // This is the next try.
        _retry.stop();
        _isRetryDue = false;
        loading = true;
        _standIn.listAsked();
        const answer = _deadline.guard(function(err, batch) {
            if (run !== _run) {
                return;
            }
            loading = false;
            _standIn.listAnswered();
            if (err) {
                _log.report(err);
                Mix.cancel(source);
                // Its next try is a regular one.
                _question = null;
                error = err.kind;
                _again = function() { _load(source, accept); };
                // Nothing to show yet: the kept photos stand in. A refused key shows none.
                if (!Errors.isOutage(error)) {
                    _keeper.standIn = null;
                } else if (_all.length === 0 && _keeper.standIn === null) {
                    _standIn.use();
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
            _retry.interval = firstRetry;
            _hurried = false;
            // In a mix a source may fail while others go on; the log writes each once an hour.
            (source.failures || []).forEach(_log.report);
            // Without the new ones it does not name: their hearts may be older than what is known.
            _records.listArrived(batch, asked);
            accept(batch);
            if (_keeper.standIn !== null) {
                _leaveKept();
            }
            _records.keepOnly(_all.map(function(p) { return p.id; }));
            _keeper.listed(serverUrl, listSource, _unhidden(batch).map(function(p) { return p.id; }));
            _checkKept(source, batch);
            _endOutage();
            // The server is there: a photo on screen that could not be looked up can be now.
            _records.lookUpOnScreen();
        });
        Mix.nextBatch(source, answer, hidden);
    }

    function _checkKept(source, batch) {
        // A list read in several batches has named them all; else only this batch counts, not
        // the photo on screen kept in front of it.
        const listed = (_batches > 1 ? _all : batch).map(function(p) { return p.id; });
        const isWhole = Mix.isComplete(source) && !_trimmed;
        // What a whole list does not name is not shown in between either.
        if (isWhole && !Period.isLimited(period, inSeason)) {
            _news.keepOnly(listed);
        }
        const part = source.random ? PhotoStandIn.Chance : PhotoStandIn.Part;
        _standIn.checkList(listed, isWhole ? PhotoStandIn.Whole : part);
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
            error = Mix.emptyKind(_source);
            _keeper.release(widgetId);
            _all = [];
            _again = function() { _restart(null); };
            _retry.interval = longestRetry;
            _retry.start();
            return;
        }
        // Unchanged: keep the list, a shuffled one would only change its order.
        if (_idList(batch) === _idList(_all)) {
            _nameAlbums(batch);
            return;
        }
        if (!current) {
            _all = batch;
            return;
        }
        const front = current.map(function(p) { return p.id; });
        _all = current.concat(batch.filter(function(p) { return !front.includes(p.id); }));
    }

    // The same photos, but an album may have another name by now.
    function _nameAlbums(batch) {
        const names = new Map(batch.map(function(p) { return [p.id, p.album]; }));
        if (_all.some(function(p) { return p.album !== names.get(p.id); })) {
            _all = _all.map(function(p) { return Object.assign({}, p, { album: names.get(p.id) }); });
        }
    }

    // front: the ids on screen, which lead the round, see reachedEnd
    function _nextRound(batch, front) {
        _stale = false;
        _replace(batch, photos.filter(function(p) { return front.includes(p.id); }));
        _fillUp();
    }

    function _append(batch) {
        const known = new Set(_all.map(function(p) { return p.id; }));
        const added = batch.filter(function(p) { return !known.has(p.id); });
        // Also a part with nothing new was read: from now on the whole list counts, see _checkKept.
        _batches++;
        if (added.length === 0) {
            // Nothing more to read on for: not asked again for the next part.
            if (_unhidden(_all).length === 0) {
                _askAnew();
            }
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
