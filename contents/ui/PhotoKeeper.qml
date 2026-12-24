import QtQuick

import "PhotoStore.js" as Store

/**
 * What a PhotoFeed keeps for while the server is away. Writing waits for the fade: the database
 * holds up the frame.
 *
 *   PhotoFeed ─► PhotoKeeper ─► PhotoStore
 */
QtObject {
    id: keeper

    // The kept photos shown instead of the server's list, or null.
    property var standIn: null
    // The photo shown last.
    property string shownId: ""

    // Longer than the fade of PhotoFader.
    readonly property int writeDelay: 1000

    // Which photos came out of the database, e.g. { "1a2b": true }
    property var _copies: ({})
    property var _waiting: []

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

    function claim(widget, source) {
        _write();
        Store.claim(widget, source, Date.now());
    }

    // A photo is on screen. True for a kept copy, which says nothing about the server.
    // photo: see PhotoStore.keep
    function show(photo) {
        const isCopy = _copies[photo.id] === true;
        const now = Date.now();
        shownId = photo.id;
        _queue(isCopy ? function() { Store.touch(photo.widget, photo.source, photo.id, now); }
                      : function() { Store.keep(photo, now); });
        return isCopy;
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
        _queue(function() { Store.tell(server, assetId, info, favorite); });
    }

    function forget(source, assetIds) {
        _write();
        Store.forget(source, assetIds);
    }

    function forgetGone(server, assetId) {
        _write();
        Store.forgetGone(server, assetId);
        if (standIn !== null && standIn.some(function(p) { return p.id === assetId; })) {
            standIn = standIn.filter(function(p) { return p.id !== assetId; });
        }
    }

    function forgetSource(source) {
        _write();
        Store.forgetSource(source);
        standIn = null;
    }
}
