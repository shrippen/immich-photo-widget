import QtQuick

/**
 * What came new into the chosen shared albums. Immich does not say when a photo joined an album,
 * so the day it came to the server counts.
 *
 *   PhotoSource ─learn─► NewPhotos ─mark()───────────► the sticker on the photo
 *                                  ├─newOnes()───────► the photo of the day
 *                                  └─nextInterlude()─► the slideshow, between two of its list
 *
 *   list        1   2   3   4   5   6   7
 *   on screen   1   2   3   N   4   5   6   M   7
 *
 * The list itself stays as it is.
 */
QtObject {
    id: news

    readonly property int days: 7
    // Every how many photos of the slideshow a new one comes in between
    readonly property int every: 4
    // So many other photos come before the same new one returns; shorter lists get none.
    readonly property int apart: 12
    // The most albums asked at one load for what is new
    readonly property int atOnce: 10
    readonly property int _dayMs: 86400000

    // Goes up with forget(): an answer asked for before that tells nothing any more.
    property int age: 0
    // { albumId: { name, photos } } as last listed
    property var _albums: ({})
    // Where the next albums to ask begin, with more than atOnce
    property int _turn: 0
    // Photos seen so far, and at which of them each was seen last, e.g. { "1a2b": 7 }
    property int _seen: 0
    property var _seenAt: ({})
    property string _last: ""
    // Photos of the list since the last one in between
    property int _since: 0
    property string _asked: ""
    // When each new photo became known, e.g. { "1a2b": 2 }, and those not seen since
    property int _arrivals: 0
    property var _arrivedAt: ({})
    property var _waiting: []
    // One of the waiting comes at the next step.
    property bool _isDue: false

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
        _arrive(entry.photos);
    }

    function _arrive(photos) {
        const added = photos.map(function(p) { return p.id; })
                            .filter(function(id) { return news._arrivedAt[id] === undefined; });
        if (added.length === 0) {
            return;
        }
        _arrivals++;
        added.forEach(function(id) { news._arrivedAt[id] = news._arrivals; });
        _waiting = _waiting.concat(added);
        _isDue = true;
    }

    // The albums to ask at this load: all of them, or the next atOnce.
    function group(list) {
        if (list.length <= atOnce) {
            return list;
        }
        const from = _turn % list.length;
        _turn = from + atOnce;
        return list.concat(list).slice(from, from + atOnce);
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

    // info with isNew and the album's name where the photo is new; info may be null.
    function mark(info, assetId) {
        const found = _found()[assetId];
        return info && found ? Object.assign({}, info, { isNew: true, album: found.album }) : info;
    }

    // The ids of all which are new, without those of `barred`
    function newOnes(barred = []) {
        return Object.keys(_found()).filter(function(id) { return !barred.includes(id); });
    }

    // These are on screen now, e.g. two side by side: one step of the walk.
    function count(ids) {
        if (ids[0] === _last) {
            return;
        }
        _last = ids[0];
        _seen++;
        ids.forEach(function(id) { news._seenAt[id] = news._seen; });
        _waiting = _waiting.filter(function(id) { return !ids.includes(id); });
        _since = ids[0] === _asked ? 0 : _since + 1;
        _asked = "";
    }

    function _isRested(id) {
        return _seenAt[id] === undefined || _seen - _seenAt[id] >= apart;
    }

    // The longest unseen first, the latest arrived of several.
    function _order(a, b) {
        return (_seenAt[a] || 0) - (_seenAt[b] || 0) || _arrivedAt[b] - _arrivedAt[a];
    }

    // The new photo to show before the list goes on, "" for none. listed: how many photos the
    // list has; barred: those on screen, coming soon anyway or hidden.
    function nextInterlude(listed, barred) {
        if (listed < apart) {
            return "";
        }
        const rested = newOnes(barred).filter(_isRested).sort(_order);
        const first = _isDue ? rested.find(function(id) { return news._waiting.includes(id); }) : undefined;
        const next = first || (_since >= every - 1 ? rested[0] : undefined);
        if (next === undefined) {
            _isDue = _isDue && _waiting.length > 0;
            return "";
        }
        _isDue = false;
        _asked = next;
        return next;
    }
    function _keep(isKept) {
        Object.keys(_albums).forEach(function(albumId) {
            const entry = _albums[albumId];
            news.learn(albumId, entry.name, entry.photos.filter(function(p) { return isKept(p.id); }));
        });
    }

    function drop(assetId) {
        _keep(function(id) { return id !== assetId; });
    }

    // The list is read as a whole, without a period: what it does not name is not there any more.
    function keepOnly(assetIds) {
        const listed = new Set(assetIds);
        _keep(function(id) { return listed.has(id); });
    }

    // Other settings: other albums
    function forget() {
        age++;
        _albums = {};
        _seen = 0;
        _seenAt = {};
        _last = "";
        _since = 0;
        _asked = "";
        _arrivals = 0;
        _arrivedAt = {};
        _waiting = [];
        _isDue = false;
    }
}
