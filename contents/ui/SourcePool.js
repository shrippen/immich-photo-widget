.pragma library
.import "ErrorKinds.js" as Errors
.import "Period.js" as Period
.import "PhotoSource.js" as Source

// The stock of one source of a mix, with its own requests: the list the source alone would have.
//
//   one list    [a b c d]          kept, goes round and round; asked anew for a refresh
//   "All photos" [..rest][batch]   the next batch when through, after the last from the start

// Requests for the years of a season at a time, for each source on its own
const PART_YEARS = 3;
// These errors say the photos may not be shown any more.
const REVOKED = [Errors.ErrorKind.GONE, Errors.ErrorKind.PERMISSION, Errors.ErrorKind.NOT_OWN];

// settings: as of PhotoSource.open, with guard(callback) (optional) giving each request its
// deadline
function make(kind, settings) {
    return {
        kind: kind,
        // A source which hangs keeps the others waiting for nothing.
        settings: Object.assign({}, settings, { slots: Period.slots(PART_YEARS) }),
        // PhotoSource of the batches, opened on `day` when first asked
        source: null,
        day: "",
        stock: [],
        // The next one to give
        at: 0,
        // Batches read from `source`
        batches: 0,
        // The stock is all there is of the source
        isRead: false,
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

function _shows(photo, hidden, used) {
    return !hidden.includes(photo.id) && !used[photo.id];
}

// How many photos the source has, Infinity while not all are known.
function size(pool, hidden) {
    if (!pool.isRead) {
        return Infinity;
    }
    return pool.stock.filter(function(p) { return _shows(p, hidden, {}); }).length;
}

// Up to `count` photos, none hidden or in `used`, which gets theirs. Nothing moves before move().
function draw(pool, count, used, hidden) {
    const length = pool.stock.length;
    const steps = pool.isRead ? length : length - pool.at;
    const photos = [];
    let at = pool.at;
    for (let step = 0; step < steps && photos.length < count; step++) {
        const photo = pool.stock[pool.isRead ? at % length : at];
        at++;
        if (_shows(photo, hidden, used)) {
            used[photo.id] = true;
            photos.push(photo);
        }
    }
    return { photos: photos, move: function() {
        pool.at = pool.isRead && length > 0 ? at % length : at;
    } };
}

// A photo which is gone or archived
function drop(pool, assetId) {
    const found = pool.stock.findIndex(function(p) { return p.id === assetId; });
    if (found < 0) {
        return;
    }
    pool.stock = pool.stock.filter(function(p) { return p.id !== assetId; });
    if (found < pool.at) {
        pool.at--;
    }
}

function _open(pool) {
    // Several albums, people or themes take turns.
    const source = Source.open(Object.assign({}, pool.settings, { merge: Source.Merge.TURNS }));
    source.standsIn = false;
    return source;
}

function _use(pool, source) {
    pool.source = source;
    pool.day = Source.dayOf(new Date());
    pool.batches = 0;
}

// The batch behind what was not shown yet, or all of the source
function _take(pool, photos) {
    const source = pool.source;
    pool.batches++;
    // A fixed number is one list; else one batch may have it all.
    const isFixed = source.settings.count !== null
                    && Source.row(pool.kind).reading !== Source.Reading.ALBUM;
    const isShort = source.random && source.streams.length === 1 && photos.length < source.size;
    pool.isRead = isFixed ? photos.length > 0 || !Source.hasMore(source)
                          : pool.batches === 1 && (isShort || !Source.hasMore(source));

    const rest = pool.isRead ? [] : pool.stock.slice(pool.at);
    const known = {};
    rest.forEach(function(p) { known[p.id] = true; });
    pool.stock = rest.concat(photos.filter(function(p) { return !known[p.id]; }));
    pool.at = 0;
    pool.remembered = source.remembered;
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

// Reads the next batch, from the start where none is left. callback(error)
function fetch(pool, callback) {
    if (pool.source === null || !Source.hasMore(pool.source)) {
        _use(pool, _open(pool));
    }
    _request(pool, pool.source, function(err, photos) {
        if (!err) {
            _take(pool, photos);
        }
        callback(err);
    });
}

// The new list takes the place of the stock, going on behind the photo given last.
function _replace(pool, fresh, photos) {
    const length = pool.stock.length;
    // At 0 a list read through has just given its last; a batch has given none yet.
    const given = pool.at > 0 ? pool.at : pool.isRead ? length : 0;
    const last = given > 0 ? pool.stock[given - 1].id : "";
    const place = pool.at;

    _use(pool, fresh);
    pool.stock = [];
    pool.at = 0;
    _take(pool, photos);

    const found = pool.stock.findIndex(function(p) { return p.id === last; });
    const at = found >= 0 ? found + 1 : Math.min(place, pool.stock.length);
    pool.at = pool.isRead && pool.stock.length > 0 ? at % pool.stock.length : at;
}

// Asks for the list anew, by the rule of a source on its own. callback(error); the stock stays
// after one.
function renew(pool, callback) {
    // Under way through more than one batch, the list comes anew after its last.
    if (pool.source === null) {
        callback(null);
        return;
    }
    if (!pool.isRead && Source.isUnderWay(pool.source, pool.batches)) {
        // The round has what came new.
        Source.lookForNew(pool.source, function() { callback(null); });
        return;
    }
    const fresh = _open(pool);
    _request(pool, fresh, function(err, photos) {
        if (!err) {
            _replace(pool, fresh, photos);
        }
        callback(err);
    });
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
