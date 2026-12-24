import QtQuick

import "PhotoStore.js" as Store

/**
 * What a PhotoFeed keeps for while the server is away. Writing waits for the fade: the database
 * holds up the frame. A slideshow turns every few seconds, so what is kept already is not
 * written again, and a full store changes only now and then.
 *
 *   PhotoFeed ─► PhotoKeeper ─► PhotoStore
 */
QtObject {
    id: keeper

    // Whether a key just read is the one that was in use.
    enum Key { SAME, NEW }

    // The kept photos shown instead of the server's list, or null.
    property var standIn: null
    // The photo shown last.
    property string shownId: ""

    // Another widget took a new key: nothing is stored until keyLoaded().
    signal outdated()

    // Longer than the fade of PhotoFader.
    readonly property int writeDelay: 1000
    // How old the time of a kept photo gets before it is written anew.
    readonly property int _touchAfter: 6 * 60 * 60 * 1000
    // Where the store is full: how often this widget puts a new photo in another's place.
    readonly property int _replaceEvery: 10 * 60 * 1000

    // Which photos came out of the database, e.g. { "1a2b": true }
    property var _copies: ({})
    property var _waiting: []
    // The server's mark when its key was last read; undefined: not read from the wallet.
    property var _mark
    // The mark a new read was asked for, and the photo that waits for it.
    property var _reported
    property var _held: null
    // What is written about photos of the source, so nothing is written twice; whether one is
    // kept at all is for the database to say.
    // { "1a2b": { shown, info (JSON or null), favorite (or null), isQueued } }
    property var _known: ({})
    property bool _isFull: false
    property double _replacedAt: 0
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
            if (Date.now() - keeper._sweptAt >= keeper._sweepEvery) {
                keeper._sweep();
            }
        }
    }

    // A claim drops what is too old, too.
    function _sweep() {
        _write();
        _sweptAt = Date.now();
        Store.claim(_widget, _source, _sweptAt);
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

    // The key of this server has just been read. With the same one, the photo held back is
    // stored now; with another it may be the old account's.
    function keyLoaded(server, key) {
        const held = _held;
        _mark = Store.mark(server);
        _held = null;
        if (key === PhotoKeeper.Key.SAME && held !== null) {
            show(held);
        }
    }

    function claim(widget, source) {
        _widget = widget;
        _source = source;
        _sweep();

        const known = {};
        Store.photos(source).forEach(function(p) {
            known[p.id] = { shown: p.shown, info: p.info === null ? null : JSON.stringify(p.info),
                            favorite: p.isFavorite };
        });
        _known = known;
        _isFull = false;
        _held = null;
    }

    function release(widget) {
        _write();
        Store.release(widget, Date.now());
        _source = "";
    }

    // A photo is on screen. True for a kept copy, which says nothing about the server. Whether
    // it is kept says the database alone: another widget may have taken it since.
    // photo: see PhotoStore.keep
    function show(photo) {
        const isCopy = _copies[photo.id] === true;
        shownId = photo.id;

        const seen = Store.look(photo.server, photo.source, photo.id);
        if (_mark !== undefined && seen.mark !== _mark) {
            _outdate(photo, seen.mark);
        } else if (seen.isKept || _known[photo.id]?.isQueued) {
            _refresh(photo);
        } else if (!isCopy) {
            _add(photo, seen.hasOwn);
        }
        return isCopy;
    }

    // Nothing is stored with an old key; asked to read it once for each new one.
    function _outdate(photo, mark) {
        _held = photo;
        if (mark !== _reported) {
            _reported = mark;
            outdated();
        }
    }

    // Kept already: only its time now and then, and what is new about it.
    function _refresh(photo) {
        // Kept by another widget of this source: nothing is known of it here yet.
        const known = _known[photo.id] || (_known[photo.id] = { shown: 0, info: null, favorite: null });
        const now = Date.now();
        if (now - known.shown >= _touchAfter) {
            known.shown = now;
            _queue(function() { Store.touch(photo.widget, photo.source, photo.id, now); });
        }
        tell(photo.server, photo.id, photo.info, photo.favorite);
    }

    function _add(photo, hasOwn) {
        const now = Date.now();
        const isDue = now - _replacedAt >= _replaceEvery;
        if (_isFull && !isDue && hasOwn) {
            return;
        }
        const known = { shown: now, info: photo.info === null ? null : JSON.stringify(photo.info),
                        favorite: photo.favorite, isQueued: true };
        _known[photo.id] = known;
        const marked = Object.assign({ mark: _mark }, photo);

        _queue(function() {
            const outcome = Store.keep(marked, now, isDue ? Store.WhenFull.REPLACE : Store.WhenFull.SKIP);
            known.isQueued = false;
            keeper._isFull = outcome === Store.Outcome.FULL || outcome === Store.Outcome.REPLACED;
            if (outcome === Store.Outcome.REPLACED) {
                keeper._replacedAt = now;
            }
            // A new key was entered while this one waited.
            if (outcome === Store.Outcome.OUTDATED) {
                keeper._outdate(photo, Store.mark(photo.server));
            }
        });
    }

    // The ids kept of the claimed source.
    function ids() {
        return Store.ids(_source);
    }

    // The data URI of a kept photo to show, or "".
    function copy(source, assetId) {
        _write();
        const uri = Store.picture(source, assetId);
        _copies[assetId] = uri !== "";
        return uri;
    }

    // The server sent this one.
    function fetched(assetId) {
        delete _copies[assetId];
    }

    function photos(source) {
        _write();
        return Store.photos(source);
    }

    // info or favorite: null while unknown
    function tell(server, assetId, info, favorite) {
        const known = _known[assetId];
        if (!known) {
            return;
        }
        const text = info === null ? null : JSON.stringify(info);
        const isNewInfo = text !== null && text !== known.info;
        const isNewHeart = favorite !== null && favorite !== known.favorite;
        if (!isNewInfo && !isNewHeart) {
            return;
        }
        known.info = isNewInfo ? text : known.info;
        known.favorite = isNewHeart ? favorite : known.favorite;
        _queue(function() { Store.tell(server, assetId, info, favorite); });
    }

    function forget(source, assetIds) {
        _write();
        Store.forget(source, assetIds);
        // There may be room again.
        _isFull = false;
    }

    function forgetGone(server, assetId) {
        _write();
        Store.forgetGone(server, assetId);
        _isFull = false;
        if (standIn !== null && standIn.some(function(p) { return p.id === assetId; })) {
            standIn = standIn.filter(function(p) { return p.id !== assetId; });
        }
    }

    function forgetServer(server) {
        _write();
        Store.forgetServer(server);
        _isFull = false;
        standIn = null;
    }

    function forgetSource(source) {
        _write();
        Store.forgetSource(source);
        _isFull = false;
        standIn = null;
    }
}
