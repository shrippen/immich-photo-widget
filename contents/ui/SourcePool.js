.pragma library
.import "ErrorKinds.js" as Errors
.import "Period.js" as Period
.import "PhotoSource.js" as Source

// The stock of one source of a mix, with its own requests: the list the source alone would have.
//
//   one list      [a b c d]        kept, goes round and round; asked anew for a refresh
//   large         [..rest][batch]  the next batch when through, after the last from the start
//   small, in batches              large until the last one is there, then one list
//
// A list held whole is read anew beside it, a few batches a round, and replaced when done.

// A source with more photos than this is not held as one list.
const WHOLE_MAX = 1000;
// The most batches of a reading beside the list, in one round and altogether
var ROUND_READS = 2;
const READS_MAX = 40;
// Random batches in a row without a new photo after which all of them are taken as read: of 900
// photos about one is missed.
const DRY_BATCHES = 3;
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
        // Batches read from `source`, and all they brought; null once that is too much to hold
        batches: 0,
        pass: [],
        // Random batches in a row which brought nothing new
        dry: 0,
        // The list being read anew beside this one, and whether another reading is due after it
        reader: null,
        isDue: false,
        // Batches read beside the list in this round
        reads: 0,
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

function _without(photos, others) {
    const known = {};
    others.forEach(function(p) { known[p.id] = true; });
    return photos.filter(function(p) { return !known[p.id]; });
}

// A photo which is gone or archived
function drop(pool, assetId) {
    if (pool.reader !== null) {
        drop(pool.reader, assetId);
    }
    const isOther = function(p) { return p.id !== assetId; };
    if (pool.pass !== null) {
        pool.pass = pool.pass.filter(isOther);
    }
    const found = pool.stock.findIndex(function(p) { return p.id === assetId; });
    if (found < 0) {
        return;
    }
    pool.stock = pool.stock.filter(isOther);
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
    pool.pass = [];
    pool.dry = 0;
}

// The batch behind what was not shown yet; with isRead it is all there is.
function _hold(pool, photos, isRead) {
    const rest = isRead ? [] : pool.stock.slice(pool.at);
    pool.stock = rest.concat(_without(photos, rest));
    pool.at = 0;
    pool.isRead = isRead;
}

// All batches brought as one list, what was not shown yet at its end.
function _holdAll(pool, photos) {
    let unshown = pool.stock.slice(pool.at);
    // Random ones of before a refresh may be gone.
    if (pool.source.random) {
        unshown = unshown.filter(function(p) { return pool.pass.some(function(q) { return q.id === p.id; }); });
    }
    const next = unshown.concat(_without(photos, pool.pass));
    pool.pass = pool.pass.concat(_without(photos, pool.pass));
    const shown = _without(pool.pass, next);
    pool.stock = shown.concat(next);
    pool.at = pool.stock.length > 0 ? shown.length % pool.stock.length : 0;
    pool.isRead = true;
}

// A fixed number is one list. Random photos are drawn anew at its end, unless there are fewer
// than the number.
function _takeNumber(pool, photos) {
    const source = pool.source;
    const isAll = source.random ? photos.length < source.settings.count : photos.length > 0;
    _hold(pool, photos, isAll || !Source.hasMore(source));
}

function _take(pool, photos) {
    const source = pool.source;
    pool.batches++;
    pool.remembered = source.remembered;

    if (source.settings.count !== null && Source.row(pool.kind).reading !== Source.Reading.ALBUM) {
        _takeNumber(pool, photos);
        return;
    }

    const fresh = pool.pass === null ? photos : _without(photos, pool.pass);
    if (pool.pass !== null && pool.pass.length + fresh.length > WHOLE_MAX) {
        pool.pass = null;
    }
    // All of it: at the end of the source, or random photos with no more than asked for, or
    // nothing new for a while.
    pool.dry = fresh.length === 0 ? pool.dry + 1 : 0;
    const isShort = source.random && !source.limited && photos.length < source.size;
    const isDone = !Source.hasMore(source) || isShort || source.random && pool.dry >= DRY_BATCHES;
    if (pool.pass !== null && isDone) {
        _holdAll(pool, photos);
        return;
    }
    if (pool.pass !== null) {
        pool.pass = pool.pass.concat(fresh);
    }
    _hold(pool, photos, false);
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
    // A reading beside the list begins anew.
    if (pool.reader !== null) {
        Source.cancel(pool.reader.source);
        pool.reader = null;
        pool.isDue = true;
    }
}

// Reads the next batch, from the start where none is left. callback(error)
function fetch(pool, callback) {
    if (pool.source === null || !Source.hasMore(pool.source)) {
        _use(pool, _open(pool));
        // From the start: nothing read before counts.
        pool.isDue = false;
    }
    _request(pool, pool.source, function(err, photos) {
        if (!err) {
            _take(pool, photos);
        }
        callback(err);
    });
}

// The new list takes the place of the stock, going on behind the photo given last.
function _replace(pool, fresh) {
    const length = pool.stock.length;
    // At 0 a list read through has just given its last; a batch has given none yet.
    const given = pool.at > 0 ? pool.at : pool.isRead ? length : 0;
    const last = given > 0 ? pool.stock[given - 1].id : "";
    const place = pool.at;

    // Nothing of the new one was shown: in the order it came.
    const isWhole = fresh.isRead && fresh.pass !== null && fresh.pass.length > 0;
    pool.stock = isWhole ? fresh.pass : fresh.stock;
    pool.source = fresh.source;
    pool.day = fresh.day;
    pool.batches = fresh.batches;
    pool.pass = fresh.pass;
    pool.isRead = fresh.isRead;
    pool.remembered = fresh.remembered;

    const found = pool.stock.findIndex(function(p) { return p.id === last; });
    const at = found >= 0 ? found + 1 : Math.min(place, pool.stock.length);
    pool.at = pool.isRead && pool.stock.length > 0 ? at % pool.stock.length : at;
}

// Reads the list beside the stock, at most ROUND_READS batches a round; done, it takes its place.
function _readOn(pool, callback) {
    const reader = pool.reader;
    if (pool.reads >= ROUND_READS) {
        callback(null);
        return;
    }
    pool.reads++;
    _request(pool, reader.source, function(err, photos) {
        if (err) {
            pool.reader = null;
            callback(err);
            return;
        }
        _take(reader, photos);
        // A list held whole is so again before it takes the place.
        const isMore = !reader.isRead && reader.pass !== null && reader.pass.length > 0;
        if (pool.isRead && isMore && reader.batches < READS_MAX) {
            _readOn(pool, callback);
            return;
        }
        pool.reader = null;
        _replace(pool, reader);
        callback(null);
    });
}

function _startReading(pool) {
    pool.reader = make(pool.kind, pool.settings);
    _use(pool.reader, _open(pool.reader));
    pool.isDue = false;
}

// Whether a reading beside the list goes on, or is due.
function isReading(pool) {
    return pool.reader !== null || pool.isDue && pool.isRead;
}

// Goes on reading beside the list. callback(error)
function resume(pool, callback) {
    if (pool.reader === null) {
        _startReading(pool);
    }
    _readOn(pool, callback);
}

// Asks for the list anew, by the rule of a source on its own. callback(error); the stock stays
// after one.
function renew(pool, callback) {
    if (pool.source === null) {
        callback(null);
        return;
    }
    // One reading at a time: another one follows it.
    if (pool.reader !== null) {
        pool.isDue = true;
        _readOn(pool, callback);
        return;
    }
    // Under way through more than one batch, the list comes anew after its last; what was read
    // before now is read again once all is there.
    if (!pool.isRead && Source.isUnderWay(pool.source, pool.batches)) {
        // Random batches are new each time: what counts is what is read from now on.
        if (pool.source.random && pool.pass !== null) {
            pool.pass = [];
            pool.dry = 0;
        } else {
            pool.isDue = true;
        }
        // The round has what came new.
        Source.lookForNew(pool.source, function() { callback(null); });
        return;
    }
    _startReading(pool);
    _readOn(pool, callback);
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
        pool.pass = [];
        pool.at = 0;
        pool.isRead = false;
        pool.isDue = false;
        pool.source = null;
    }
}
