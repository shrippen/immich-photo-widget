.pragma library
.import "ErrorKinds.js" as Errors
.import "ImmichApi.js" as API

// Turns the chosen source into batches of photos, so a library of any size stays small in
// memory. A source is a list of streams, one per album or person; each batch takes the next page
// of every stream.
//
//   settings ──open()──► source { streams } ──nextBatch()──► photos, again and again

var Kind = {
    RECENT: "recent",
    FAVORITES: "favorites",
    RANDOM: "random",
    ALBUM: "album",
    PEOPLE: "people"
};

const BATCH_SIZE = 250;

function _filters(settings) {
    switch (settings.kind) {
    case Kind.FAVORITES:
        return [{ isFavorite: true }];
    case Kind.ALBUM:
        return settings.ids.map(function(id) { return { albumIds: [id] }; });
    case Kind.PEOPLE: // one stream each: several ids in one search mean "all of them in one photo"
        return settings.ids.map(function(id) { return { personIds: [id] }; });
    default:
        return [{}];
    }
}

// settings: { server, key, kind, ids, count (null: all photos), shuffle }
function open(settings) {
    const isAlbum = settings.kind === Kind.ALBUM;
    const wantsAll = settings.count === null || isAlbum;
    const isRandom = settings.kind === Kind.RANDOM || (settings.shuffle && wantsAll);

    return {
        settings: settings,
        random: isRandom,
        // One page of `count` photos, or pages until the end.
        single: !wantsAll && !isRandom,
        // Counts the batches asked for; the answer to an earlier one is dropped.
        turn: 0,
        size: settings.count === null || isAlbum ? BATCH_SIZE : settings.count,
        streams: _filters(settings).map(function(filter) {
            return { filter: filter, next: null, done: false, tried: false };
        })
    };
}

// Forgets the batch on its way, after waiting too long for it.
function cancel(source) {
    source.turn++;
}

function hasMore(source) {
    return source.streams.some(function(s) { return !s.done; });
}

// Streams change only when a batch arrived.
function _hasStarted(source) {
    return source.streams.some(function(s) { return s.done || s.tried; });
}

function shuffled(list) {
    const out = list.slice();
    for (let i = out.length - 1; i > 0; i--) {
        const j = Math.floor(Math.random() * (i + 1));
        [out[i], out[j]] = [out[j], out[i]];
    }
    return out;
}

// What reading one stream brought; the stream moves on only when the whole batch arrived.
function _step(stream, photos, changes) {
    return { photos: photos, move: function() { Object.assign(stream, changes); } };
}

function _search(source, stream, callback) {
    const s = source.settings;
    if (source.random) {
        API.searchRandom(s.server, s.key, stream.filter, source.size, function(err, photos) {
            callback(err, err ? null : _step(stream, photos, { tried: true, done: photos.length === 0 }));
        });
        return;
    }

    API.searchPage(s.server, s.key, stream.filter, source.size, stream.next, function(err, page) {
        if (err) {
            callback(err, null);
            return;
        }
        callback(null, _step(stream, page.photos, {
            tried: true,
            next: page.next,
            done: source.single || page.next === null
        }));
    });
}

function _readStream(source, stream, callback) {
    const s = source.settings;
    if (s.kind !== Kind.ALBUM || stream.tried) {
        _search(source, stream, callback);
        return;
    }

    API.albumPhotos(s.server, s.key, stream.filter.albumIds[0], function(err, photos) {
        if (err) {
            callback(err, null);
            return;
        }
        if (photos === null) {
            _search(source, stream, callback);
            return;
        }
        callback(null, _step(stream, photos, { done: true }));
    });
}

function _unique(photos) {
    const seen = {};
    return photos.filter(function(p) {
        if (seen[p.id]) {
            return false;
        }
        seen[p.id] = true;
        return true;
    });
}

// Only an album or a person can be gone; the other sources are always there.
function _canBeGone(source) {
    return [Kind.ALBUM, Kind.PEOPLE].includes(source.settings.kind);
}

// callback(error, photos). One album that is gone does not stop the others; GONE means that
// nothing of the choice is left. After an error the same batch can be asked for again.
function nextBatch(source, callback) {
    const open = source.streams.filter(function(s) { return !s.done; });
    const turn = ++source.turn;
    const steps = [];
    const goneStreams = [];
    let waiting = open.length;
    let error = null;
    let gone = null;

    function finish() {
        const failed = error || (steps.length > 0 || _hasStarted(source) ? null : gone);
        if (failed) {
            callback(failed, null);
            return;
        }

        goneStreams.forEach(function(stream) { stream.done = true; });
        steps.forEach(function(step) { step.move(); });
        const photos = steps.reduce(function(all, step) { return all.concat(step.photos); }, []);
        const batch = _unique(photos);
        callback(null, source.settings.shuffle ? shuffled(batch) : batch);
    }

    open.forEach(function(stream) {
        _readStream(source, stream, function(err, step) {
            if (turn !== source.turn) {
                return;
            }
            if (err && err.kind === Errors.ErrorKind.GONE && _canBeGone(source)) {
                gone = err;
                goneStreams.push(stream);
            } else if (err && err.kind === Errors.ErrorKind.GONE) {
                error = { kind: Errors.ErrorKind.SERVER, detail: err.detail };
            } else if (err) {
                error = err;
            } else {
                steps.push(step);
            }

            waiting--;
            if (waiting === 0) {
                finish();
            }
        });
    });
}
