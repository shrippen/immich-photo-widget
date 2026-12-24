.pragma library
.import "ErrorKinds.js" as Errors
.import "PhotoSource.js" as Source

// The stock of one source of a mix, with its own requests.
//
//   read through   [a b c d]     kept, goes round and round; asked anew only for a refresh
//   large          ... [e f g]   read page by page; what was shown leaves past KEEP_MAX

// More photos than this are not held for going round
const KEEP_MAX = 1000;
// These errors say the photos may not be shown any more.
const REVOKED = [Errors.ErrorKind.GONE, Errors.ErrorKind.PERMISSION, Errors.ErrorKind.NOT_OWN];

// settings: as of PhotoSource.open, with guard(callback) (optional) giving each request its
// deadline
function make(kind, settings) {
    return {
        kind: kind,
        settings: settings,
        // PhotoSource of the pages, opened on `day` when first asked
        source: null,
        day: "",
        stock: [],
        // The next one to give
        at: 0,
        // The stock still has everything since the first page; no page is left
        isKept: true,
        isRead: false,
        // Where the unshown pages begin, and what was given of them
        mark: null,
        drawn: [],
        // The first page as last read, to tell new photos
        head: null,
        remembered: [],
        isStale: false,
        isBusy: false,
        // Took so long that a round went without it
        isSlow: false,
        // Counts the requests; the answer to a dropped one is not taken.
        request: 0,
        error: null,
        failedAt: 0,
        fills: 0
    };
}

// All photos of the source are in the stock.
function isWhole(pool) {
    return pool.isRead && pool.isKept;
}

function _shows(photo, hidden, used) {
    return !hidden.includes(photo.id) && !used[photo.id];
}

// How many photos the source has, Infinity while not all are known.
function size(pool, hidden) {
    if (!isWhole(pool)) {
        return Infinity;
    }
    return pool.stock.filter(function(p) { return _shows(p, hidden, {}); }).length;
}

// Up to `count` photos, none hidden or in `used`, which gets theirs. Nothing moves before move().
function draw(pool, count, used, hidden) {
    const length = pool.stock.length;
    const around = isWhole(pool);
    const steps = around ? length : length - pool.at;
    const photos = [];
    let at = pool.at;
    for (let step = 0; step < steps && photos.length < count; step++) {
        const photo = pool.stock[around ? at % length : at];
        at++;
        if (_shows(photo, hidden, used)) {
            used[photo.id] = true;
            photos.push(photo);
        }
    }
    return { photos: photos, move: function() {
        pool.at = around && length > 0 ? at % length : at;
        photos.forEach(function(p) { pool.drawn.push(p.id); });
    } };
}

function _open(pool) {
    const isSmart = Source.row(pool.kind).reading === Source.Reading.SMART;
    // Themes keep to their best matches, all of which a round can draw from. Several albums,
    // people or themes take turns.
    const source = Source.open(Object.assign({}, pool.settings, { merge: Source.Merge.TURNS },
                                             isSmart ? { count: null } : {}));
    // A large source goes on page by page.
    source.single = isSmart;
    source.standsIn = false;
    return source;
}

function _copy(streams) {
    return streams.map(function(stream) {
        const slices = stream.slices === null ? null
            : stream.slices.map(function(s) { return Object.assign({}, s); });
        return Object.assign({}, stream, { slices: slices });
    });
}

// One request with its deadline. callback(error, photos), not for a dropped one.
function _request(pool, source, callback) {
    const request = ++pool.request;
    const answer = function(err, photos) {
        if (request !== pool.request) {
            return;
        }
        if (err) {
            Source.cancel(source);
        }
        callback(err, photos);
    };
    const guard = pool.settings.guard;
    Source.nextBatch(source, guard ? guard(answer) : answer);
}

// Forgets the request on its way.
function cancel(pool) {
    pool.request++;
    pool.isBusy = false;
    if (pool.source !== null) {
        Source.cancel(pool.source);
    }
}

// What a page brought, behind the stock
function _add(pool, source, photos) {
    const known = {};
    pool.stock.forEach(function(p) { known[p.id] = true; });
    const added = photos.filter(function(p) { return !known[p.id] && !pool.drawn.includes(p.id); });
    // Random ones never end by themselves: fewer than asked for, or nothing new, is all.
    const isAll = source.random && (photos.length < source.size && source.streams.length === 1
                                    || photos.length > 0 && added.length === 0);
    pool.stock = pool.stock.concat(added);
    pool.isRead = isAll || !Source.hasMore(source);
    pool.remembered = source.remembered;
    if (pool.stock.length > KEEP_MAX && pool.at > 0) {
        pool.stock = pool.stock.slice(pool.at);
        pool.at = 0;
        pool.isKept = false;
    }
}

// Reads the next page, from the start where none is left. callback(error)
function fetch(pool, callback) {
    if (pool.source === null || !Source.hasMore(pool.source)) {
        pool.source = _open(pool);
        pool.day = Source.dayOf(new Date());
        pool.stock = [];
        pool.at = 0;
        pool.isKept = true;
        pool.isRead = false;
        pool.drawn = [];
    }
    const source = pool.source;
    if (pool.at >= pool.stock.length) {
        pool.mark = _copy(source.streams);
        pool.drawn = [];
    }
    _request(pool, source, function(err, photos) {
        if (!err) {
            if (pool.head === null) {
                pool.head = photos.map(function(p) { return p.id; });
            }
            _add(pool, source, photos);
        }
        callback(err);
    });
}

// All of it anew, to take the place of the stock: what has left the source is gone then.
function _replace(pool, callback) {
    const fresh = make(pool.kind, pool.settings);
    const read = function() {
        _request(pool, fresh.source, function(err, photos) {
            if (err) {
                callback(err);
                return;
            }
            _add(fresh, fresh.source, photos);
            if (!fresh.isRead && fresh.stock.length < KEEP_MAX && photos.length > 0) {
                read();
                return;
            }
            _takeOver(pool, fresh);
            callback(null);
        });
    };
    fresh.source = _open(fresh);
    read();
}

// Goes on behind the photo given last.
function _takeOver(pool, fresh) {
    const length = pool.stock.length;
    const last = length > 0 ? pool.stock[(pool.at + length - 1) % length].id : "";
    const found = fresh.stock.findIndex(function(p) { return p.id === last; });
    const at = found >= 0 ? found + 1 : Math.min(pool.at, fresh.stock.length);
    pool.source = fresh.source;
    pool.day = Source.dayOf(new Date());
    pool.stock = fresh.stock;
    pool.at = fresh.stock.length > 0 ? at % fresh.stock.length : 0;
    pool.isKept = fresh.isKept;
    pool.isRead = fresh.isRead;
    pool.remembered = fresh.remembered;
}

// A large source keeps its place: its unshown pages are read again, and new photos of the first
// page come before them.
function _rewind(pool, callback) {
    const source = pool.source;
    Source.cancel(source);
    if (pool.mark !== null) {
        source.streams = _copy(pool.mark);
    }
    pool.stock = [];
    pool.at = 0;
    pool.isKept = false;
    pool.isRead = false;

    const reading = Source.row(pool.kind).reading;
    const isListed = reading === Source.Reading.PAGES || reading === Source.Reading.ALBUM;
    if (!isListed || source.random) {
        callback(null);
        return;
    }
    const first = _open(pool);
    _request(pool, first, function(err, photos) {
        if (!err) {
            const head = pool.head || [];
            pool.stock = photos.filter(function(p) { return !head.includes(p.id); });
            pool.head = photos.map(function(p) { return p.id; });
        }
        callback(err);
    });
}

// Asks for the photos anew. callback(error); the stock stays after one.
function renew(pool, callback) {
    pool.isStale = false;
    if (pool.source === null) {
        callback(null);
        return;
    }
    if (isWhole(pool)) {
        _replace(pool, callback);
        return;
    }
    _rewind(pool, callback);
}

// After a request: what to make of its error.
function settle(pool, err) {
    pool.isBusy = false;
    pool.isSlow = false;
    pool.error = err;
    if (!err) {
        return;
    }
    pool.failedAt = Date.now();
    if (REVOKED.includes(err.kind)) {
        pool.stock = [];
        pool.at = 0;
        pool.isRead = false;
        pool.source = null;
    }
}
