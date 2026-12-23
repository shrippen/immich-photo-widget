import QtQuick

import "ErrorKinds.js" as Errors
import "ImmichApi.js" as API
import "PhotoSource.js" as Source

/**
 * The photos to show: loads them in batches, keeps the list fresh and tries again after an error.
 * Photos already loaded stay when the server is away, but not when their album was deleted.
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

    // What came of it
    property var photos: []
    // The source the photos are of; it lags behind chosenSource until the list is emptied.
    property string listSource: ""
    property bool loading: false
    property string error: Errors.ErrorKind.NONE
    // Why no photo can be shown although the list is there. Only the fader knows: it sets it.
    property string photoError: Errors.ErrorKind.NONE

    // A photo that failed in an outage is worth another try.
    signal photoDue()

    // From here on the oldest entries leave when new ones come.
    property int maxPhotos: 1000
    property int patience: 60000
    property int firstRetry: 7000
    readonly property int longestRetry: 300000

    property var _source: null
    property int _batches: 0
    property bool _trimmed: false
    // Due for a refresh, which waits for the end of the list.
    property bool _stale: false
    property var _again: null
    // A photo has already brought the next try forward, since the list last loaded.
    property bool _hurried: false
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
        onTriggered: feed._tryAgain()
    }

    readonly property Deadline _deadline: Deadline {
        limit: feed.patience
    }

    readonly property ErrorLog _log: ErrorLog {}

    readonly property Timer _refresh: Timer {
        interval: feed.refreshSeconds * 1000
        repeat: true
        running: feed.photos.length > 0
        onTriggered: feed.refresh()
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

    // Starts over with the current settings.
    function reload() {
        _run++;
        _retry.stop();
        _retry.interval = firstRetry;
        _hurried = false;
        loading = false;
        photoError = Errors.ErrorKind.NONE;
        error = _missing();
        listSource = chosenSource;
        photos = [];
        if (error === Errors.ErrorKind.NONE) {
            _restart(null);
        }
    }

    // Looks for new and archived photos. In the middle of a large library or of random photos
    // that would lose the place: there it waits for the end of the list.
    function refresh() {
        if (loading || !_source) {
            return;
        }
        if (keepsPlace && (_source.random || _batches > 1)) {
            _stale = true;
            // No list to tell whether the server is back: the photo finds out.
            if (Errors.isOutage(photoError)) {
                photoDue();
            }
            return;
        }
        _restart(null);
    }

    // The slideshow has reached the last photo.
    function reachedEnd() {
        if (loading || !_source) {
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
        API.loadPhoto(serverUrl, apiKey, assetId, _log.watch(callback));
    }

    // callback(error): GONE when the photo was deleted or archived.
    function checkPhoto(assetId, callback) {
        API.checkPhoto(serverUrl, apiKey, assetId, _log.watch(callback));
    }

    // A photo could be shown: the server is back, so a list that could not reach it need not wait.
    // Only once until the list has loaded: where just the list fails, every photo would ask for it.
    // A list the server answers with an error keeps its pace.
    function photoArrived() {
        photoError = Errors.ErrorKind.NONE;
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
        });
    }

    function _load(source, accept) {
        const run = _run;
        // This is the next try.
        _retry.stop();
        loading = true;
        Source.nextBatch(source, _deadline.guard(function(err, batch) {
            if (run !== _run) {
                return;
            }
            loading = false;
            if (err) {
                _log.report(err);
                Source.cancel(source);
                error = err.kind;
                _again = function() { _load(source, accept); };
                if (error === Errors.ErrorKind.GONE) {
                    photos = [];
                    _again = function() { _restart(null); };
                }
                _retry.start();
                return;
            }
            error = Errors.ErrorKind.NONE;
            _retry.interval = firstRetry;
            _hurried = false;
            accept(batch);
            _endOutage();
        }));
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
            photos = [];
            _again = function() { _restart(null); };
            _retry.interval = longestRetry;
            _retry.start();
            return;
        }
        // Unchanged: keep the list, a shuffled one would only change its order.
        if (_idList(batch) === _idList(photos)) {
            return;
        }
        if (!current) {
            photos = batch;
            return;
        }
        photos = [current].concat(batch.filter(function(p) { return p.id !== current.id; }));
    }

    function _append(batch) {
        const known = new Set(photos.map(function(p) { return p.id; }));
        const added = batch.filter(function(p) { return !known.has(p.id); });
        if (added.length === 0) {
            return;
        }
        _batches++;
        const all = photos.concat(added);
        // The new ones stay, however many: they were not shown yet. So does the one on screen.
        const kept = Math.max(maxPhotos, added.length + 1);
        _trimmed = _trimmed || all.length > kept;
        photos = all.slice(-kept);
    }
}
