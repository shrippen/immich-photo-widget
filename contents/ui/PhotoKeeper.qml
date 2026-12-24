import QtQuick

import "PhotoStore.js" as Store

/**
 * What a PhotoFeed keeps for while the server is away, each widget on its own. Writing waits for
 * the fade: the database holds up the frame. A slideshow turns every few seconds, so what is kept
 * already is not written again, and a full store changes only now and then.
 *
 *   PhotoFeed ─► PhotoKeeper ─► PhotoStore
 */
QtObject {
    id: keeper

    // The kept photos shown instead of the server's list, or null.
    property var standIn: null
    // The photo shown last.
    property string shownId: ""
    // A new key took the kept photos and none came since, see PhotoStore.lostToNewKey.
    property bool lostToNewKey: false

    // Longer than the fade of PhotoFader.
    readonly property int writeDelay: 1000
    // How old the time of a kept photo gets before it is written anew.
    readonly property int _touchAfter: 6 * 60 * 60 * 1000
    // Where the store is full: how often a new photo takes another's place.
    readonly property int _replaceEvery: 10 * 60 * 1000

    // Which photos came out of the database, e.g. { "1a2b": true }
    property var _copies: ({})
    property var _waiting: []
    // What shownId was shown with, see PhotoStore.keep; null when it must not be kept.
    property var _shown: null
    // What is kept, so nothing is written twice. Only this widget changes its rows.
    // { "1a2b": { shown, info (JSON or null), favorite (or null), thumbhash (or "") } }
    property var _known: ({})
    property bool _isFull: false
    property double _replacedAt: 0
    // The server's mark when its key was last read; undefined: not read from the wallet.
    property var _mark
    // Whose claim it is, and when what is too old was last dropped.
    property string _widget: ""
    property string _source: ""
    property double _sweptAt: 0
    readonly property int _sweepEvery: 24 * 60 * 60 * 1000

    // Looks at the clock: a timer of a whole day stands still while the computer sleeps.
    readonly property Timer _daily: Timer {
        interval: 60 * 60 * 1000
        repeat: true
        running: keeper._source !== ""
        onTriggered: {
            if (Date.now() - keeper._sweptAt < keeper._sweepEvery) {
                return;
            }
            // A photo that stays on screen does not get too old.
            if (keeper._shown !== null && keeper._known[keeper._shown.id]) {
                keeper._refresh(keeper._shown);
            }
            keeper._sweep();
        }
    }

    // A claim drops what is too old, too.
    function _sweep() {
        _write();
        _sweptAt = Date.now();
        Store.claim(_widget, _source, _sweptAt);
        _read();
    }

    // What the database has of this widget.
    function _read() {
        const known = {};
        Store.photos(_widget).forEach(function(p) {
            known[p.id] = { shown: p.shown, info: p.info === null ? null : JSON.stringify(p.info),
                            favorite: p.isFavorite, thumbhash: p.thumbhash };
        });
        _known = known;
        _isFull = false;
        lostToNewKey = Store.lostToNewKey(_widget);
    }

    readonly property Timer _later: Timer {
        interval: keeper.writeDelay
        onTriggered: keeper._write()
    }

    function _queue(write) {
        _waiting.push(write);
        _later.restart();
    }

    function _write() {
        _later.stop();
        _waiting.splice(0).forEach(function(write) { write(); });
    }

    // The key of this server has just been read: see PhotoStore.keyRead.
    function keyLoaded(widget, server) {
        _write();
        _widget = widget;
        _mark = Store.keyRead(widget, server);
        _read();
    }

    function claim(widget, source) {
        _widget = widget;
        _source = source;
        _sweep();
    }

    function release(widget) {
        _write();
        Store.release(widget);
        _known = {};
        _isFull = false;
        lostToNewKey = false;
        standIn = null;
    }

    // A photo is on screen. True for a kept copy, which says nothing about the server.
    // photo: see PhotoStore.keep
    function show(photo) {
        const isCopy = _copies[photo.id] === true;
        if (isCopy) {
            // A copy is the picture as kept, whatever the server has by now.
            photo.thumbhash = "";
        }
        shownId = photo.id;
        _shown = photo;

        if (_known[photo.id]) {
            _refresh(photo);
        } else if (!isCopy) {
            _add(photo);
        }
        return isCopy;
    }

    // A fresh list names these, so the photo on screen is good with this source and key: if it
    // is not kept, e.g. since a new key, it is now, as it may stay for long.
    function listed(server, source, assetIds) {
        if (_shown === null || _shown.server !== server || !assetIds.includes(_shown.id)) {
            return;
        }
        _shown.source = source;
        if (!_known[_shown.id]) {
            _add(_shown);
        }
    }

    // Kept already: only its time now and then, and what is new about it. Edited in Immich
    // since, or kept without noting the picture: picture and details are replaced together.
    function _refresh(photo) {
        const known = _known[photo.id];
        if (photo.thumbhash && photo.thumbhash !== known.thumbhash) {
            _keep(photo, Store.WhenFull.REPLACE);
            return;
        }
        const now = Date.now();
        if (now - known.shown >= _touchAfter) {
            known.shown = now;
            const widget = _widget;
            _queue(function() { Store.touch(widget, photo.id, now); });
        }
        tell(photo.id, photo.info, photo.favorite);
    }

    function _add(photo) {
        const isDue = Date.now() - _replacedAt >= _replaceEvery;
        if (_isFull && !isDue) {
            return;
        }
        _keep(photo, isDue ? Store.WhenFull.REPLACE : Store.WhenFull.SKIP);
    }

    // Details of another picture than this one stay out of its row, e.g. the faces after a crop.
    function _fits(info, thumbhash) {
        return info === null || !info.thumbhash || info.thumbhash === thumbhash;
    }

    // whenFull: see Store.WhenFull
    function _keep(photo, whenFull) {
        const now = Date.now();
        const info = _fits(photo.info, photo.thumbhash) ? photo.info : null;
        _known[photo.id] = { shown: now, info: info === null ? null : JSON.stringify(info),
                             favorite: photo.favorite, thumbhash: photo.thumbhash };
        const marked = Object.assign({ mark: _mark }, photo, { info: info });

        _queue(function() {
            const kept = Store.keep(marked, now, whenFull);
            keeper._isFull = kept.outcome === Store.Outcome.FULL || kept.outcome === Store.Outcome.REPLACED;
            if (kept.outcome === Store.Outcome.REPLACED) {
                keeper._replacedAt = now;
            }
            const isLost = kept.outcome === Store.Outcome.FULL || kept.outcome === Store.Outcome.NOT_KEPT;
            (isLost ? [photo.id] : kept.dropped).forEach(function(id) { delete keeper._known[id]; });
            keeper.lostToNewKey = keeper.lostToNewKey && isLost;
        });
    }

    // The ids kept.
    function ids() {
        return Object.keys(_known);
    }

    // The data URI of a kept photo to show, or "".
    function copy(assetId) {
        _write();
        const uri = Store.picture(_widget, assetId);
        _copies[assetId] = uri !== "";
        return uri;
    }

    // The server sent this one.
    function fetched(assetId) {
        delete _copies[assetId];
    }

    function photos() {
        _write();
        return Store.photos(_widget);
    }

    // What is kept about a photo, or null.
    function info(assetId) {
        const known = _known[assetId];
        return known && known.info ? JSON.parse(known.info) : null;
    }

    // info or favorite: null while unknown
    function tell(assetId, info, favorite) {
        if (_shown !== null && _shown.id === assetId) {
            _shown.info = info !== null && _fits(info, _shown.thumbhash) ? info : _shown.info;
            _shown.favorite = favorite === null ? _shown.favorite : favorite;
        }
        const known = _known[assetId];
        if (!known) {
            return;
        }
        const fitting = _fits(info, known.thumbhash) ? info : null;
        const text = fitting === null ? null : JSON.stringify(fitting);
        const isNewInfo = text !== null && text !== known.info;
        const isNewHeart = favorite !== null && favorite !== known.favorite;
        if (!isNewInfo && !isNewHeart) {
            return;
        }
        known.info = isNewInfo ? text : known.info;
        known.favorite = isNewHeart ? favorite : known.favorite;
        const widget = _widget;
        _queue(function() { Store.tell(widget, assetId, fitting, favorite); });
    }

    // E.g. hidden or gone photos.
    function forget(assetIds) {
        const isMeant = function(p) { return assetIds.includes(p.id); };
        _write();
        Store.forget(_widget, assetIds);
        assetIds.forEach(function(id) { delete keeper._known[id]; });
        // There may be room again.
        _isFull = false;
        if (_shown !== null && isMeant(_shown)) {
            _shown = null;
        }
        if (standIn !== null && standIn.some(isMeant)) {
            standIn = standIn.filter(function(p) { return !isMeant(p); });
        }
    }
}
