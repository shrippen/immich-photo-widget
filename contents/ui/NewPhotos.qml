import QtQuick

/**
 * What came new into the chosen shared albums. Immich does not say when a photo joined an album,
 * so the day it came to the server counts.
 *
 *   PhotoSource ─learn─► NewPhotos ─added()──► the batch: also the new ones it does not name
 *                                  ├─woven()─► PhotoFeed.photos: every fourth a new one
 *                                  └─mark()──► the sticker on the photo
 */
QtObject {
    id: news

    readonly property int days: 7
    // Every how many photos a new one comes
    readonly property int every: 4
    readonly property int _dayMs: 86400000

    // Goes up with forget(): an answer asked for before that tells nothing any more.
    property int age: 0
    // { albumId: { name, photos } } as last listed
    property var _albums: ({})
    // Whose turn it is to be asked
    property int _turn: 0
    // { photo id: true } of those which were the photo of a day
    property var _hadDay: ({})

    // A photo that came after this is new, e.g. "2026-12-17T09:00:00.000Z"
    function since() {
        return new Date(Date.now() - days * _dayMs).toISOString();
    }

    // Read at every look, so it ends after the week also without the server.
    function _isRecent(photo) {
        return Date.parse(photo.createdAt) > Date.now() - days * _dayMs;
    }

    function _ids(entry) {
        return entry ? [entry.name].concat(entry.photos.map(function(p) { return p.id; })).join() : "";
    }

    // What an album has now, or all it has that is new
    function learn(albumId, name, photos) {
        const entry = { name: name, photos: photos.filter(_isRecent) };
        // Unchanged: nothing that shows the photos has to look again.
        if (_ids(_albums[albumId]) === _ids(entry)) {
            return;
        }
        const albums = Object.assign({}, _albums);
        albums[albumId] = entry;
        _albums = albums;
    }

    // One of them per load, one after the other
    function next(list) {
        return list[_turn++ % list.length];
    }

    // { id: { photo, album } } of all that is still new
    function _found() {
        const found = {};
        Object.values(_albums).forEach(function(entry) {
            entry.photos.filter(news._isRecent).forEach(function(p) {
                found[p.id] = { photo: p, album: entry.name };
            });
        });
        return found;
    }

    function photos() {
        return Object.values(_found()).map(function(f) { return f.photo; });
    }

    // The batch and, behind it, the new photos it does not name, e.g. old ones of a large album
    function added(batch) {
        const named = new Set(batch.map(function(p) { return p.id; }));
        // In a mix each photo tells its source.
        const isMix = batch.some(function(p) { return p.from !== undefined; });
        const more = photos().filter(function(p) { return !named.has(p.id); })
                             .map(function(p) { return isMix ? Object.assign({}, p, { from: "album" }) : p; });
        return more.length > 0 ? batch.concat(more) : batch;
    }

    // Puts the new ones after the first and then every fourth place, in turn. All others stay.
    function woven(list) {
        const found = _found();
        const fresh = list.filter(function(p) { return found[p.id] !== undefined; });
        const others = list.filter(function(p) { return found[p.id] === undefined; });
        if (fresh.length === 0 || others.length === 0) {
            return list;
        }

        const out = [];
        let placed = 0;
        others.forEach(function(photo) {
            // Second place first: the one in front is on screen.
            if (out.length % news.every === 1) {
                out.push(fresh[placed++ % fresh.length]);
            }
            out.push(photo);
        });
        // More new ones than places for them
        return out.concat(fresh.slice(placed));
    }

    // info with isNew and the album's name where the photo is new; info may be null.
    function mark(info, assetId) {
        const found = _found()[assetId];
        return info && found ? Object.assign({ isNew: true, album: found.album }, info) : info;
    }

    // The id of a new one among them that was not the photo of a day yet, or ""
    function takeNew(list) {
        const found = _found();
        const photo = list.find(function(p) { return found[p.id] !== undefined && !news._hadDay[p.id]; });
        if (photo === undefined) {
            return "";
        }
        _hadDay[photo.id] = true;
        return photo.id;
    }

    function drop(assetId) {
        Object.keys(_albums).forEach(function(albumId) {
            const entry = _albums[albumId];
            news.learn(albumId, entry.name, entry.photos.filter(function(p) { return p.id !== assetId; }));
        });
    }

    // Other settings: other albums
    function forget() {
        age++;
        _albums = {};
        _hadDay = {};
    }
}
