import QtQuick

import "ImmichApi.js" as API
import "PhotoSource.js" as Source

/**
 * The photos to show: loads them in batches, keeps the list fresh and tries again after an error.
 * Photos already loaded stay when the server is away.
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

    // What came of it
    property var photos: []
    property bool loading: false
    property string error: API.ErrorKind.NONE

    // The list never grows beyond this; the oldest entries leave first.
    property int maxPhotos: 1000
    property int firstRetry: 7000
    readonly property int longestRetry: 300000

    property var _source: null
    property int _batches: 0
    property bool _trimmed: false
    // Answers of an earlier configuration are dropped.
    property int _run: 0

    readonly property string _settings: JSON.stringify(
        [serverUrl, apiKey, kind, ids, count, useAll, shuffle])
    on_SettingsChanged: Qt.callLater(reload)

    readonly property Timer _retry: Timer {
        interval: feed.firstRetry
        onTriggered: {
            interval = Math.min(interval * 2, feed.longestRetry);
            feed._restart();
        }
    }

    readonly property Timer _refresh: Timer {
        interval: feed.refreshSeconds * 1000
        repeat: true
        running: feed.photos.length > 0
        onTriggered: feed.refresh()
    }

    function _missing() {
        if (serverUrl === "" || apiKey === "") {
            return API.ErrorKind.NOT_CONNECTED;
        }
        if (kind === Source.Kind.ALBUM && ids.length === 0) {
            return API.ErrorKind.NO_ALBUM;
        }
        if (kind === Source.Kind.PEOPLE && ids.length === 0) {
            return API.ErrorKind.NO_PERSON;
        }
        return API.ErrorKind.NONE;
    }

    // Starts over with the current settings.
    function reload() {
        _run++;
        _retry.stop();
        _retry.interval = firstRetry;
        loading = false;
        photos = [];
        error = _missing();
        if (error === API.ErrorKind.NONE) {
            _restart();
        }
    }

    // Looks for new photos. Not in the middle of a large library, nor among random photos: there
    // the next batch brings something new anyway.
    function refresh() {
        if (loading || !_source || _source.random || _batches > 1) {
            return;
        }
        _restart();
    }

    // The slideshow has reached the last photo.
    function reachedEnd() {
        if (loading || !_source) {
            return;
        }
        if (Source.hasMore(_source)) {
            _load(_source, _append);
            return;
        }
        if (_trimmed) {
            _restart();
        }
    }

    function loadPhoto(assetId, callback) {
        API.loadPhoto(serverUrl, apiKey, assetId, callback);
    }

    function _restart() {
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
            _replace(batch);
        });
    }

    function _load(source, accept) {
        const run = _run;
        loading = true;
        Source.nextBatch(source, function(err, batch) {
            if (run !== _run) {
                return;
            }
            loading = false;
            if (err) {
                error = err.kind;
                _retry.start();
                return;
            }
            error = API.ErrorKind.NONE;
            _retry.stop();
            _retry.interval = firstRetry;
            accept(batch);
        });
    }

    function _idList(list) {
        return list.map(function(p) { return p.id; }).sort().join();
    }

    function _replace(batch) {
        if (batch.length === 0) {
            photos = [];
            error = API.ErrorKind.EMPTY;
            _retry.interval = longestRetry;
            _retry.start();
            return;
        }
        // Unchanged: keep the list, a shuffled one would only change its order.
        if (_idList(batch) !== _idList(photos)) {
            photos = batch;
        }
    }

    function _append(batch) {
        const known = new Set(photos.map(function(p) { return p.id; }));
        const added = batch.filter(function(p) { return !known.has(p.id); });
        if (added.length === 0) {
            return;
        }
        _batches++;
        const all = photos.concat(added);
        _trimmed = _trimmed || all.length > maxPhotos;
        photos = all.slice(-maxPhotos);
    }
}
