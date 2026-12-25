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
// A list read to its end is read anew beside it, a few batches a round, and replaced when done.
// A larger one comes anew by itself with its next pass.
//
// A reading, the first one or one beside the list, is never begun again or emptied before its
// end: whatever asks for the list anew meanwhile gets one more reading after it. The first one
// takes what the rounds are short of, no more.
//
// The list need only be about fresh: whether a photo may still be shown is asked when its turn
// comes, see PhotoFeed.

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
        // The list being read anew beside this one, and whether another reading is due
        reader: null,
        isDue: false,
        // Batches read beside the list in this round
        reads: 0,
        // The stock is all there is of the source
        isRead: false,
        remembered: [],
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
    // Random ones of an earlier reading may be gone.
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
    const isRead = isAll || !Source.hasMore(source);
    if (!isRead) {
        pool.pass = null;
    }
    _hold(pool, photos, isRead);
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
    if (pool.reader !== null) {
        cancel(pool.reader);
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

// The new list takes the place of the stock, going on behind the photo given last, or the last
// one given before it which is still there.
function _replace(pool, fresh) {
    const length = pool.stock.length;
    // At 0 a list read through has just given its last; a batch has given none yet.
    const given = pool.at > 0 ? pool.at : pool.isRead ? length : 0;
    const before = pool.stock.slice(0, given).reverse();

    // Nothing of the new one was shown: in the order it came.
    const isWhole = fresh.isRead && fresh.pass !== null && fresh.pass.length > 0;
    pool.stock = isWhole ? fresh.pass : fresh.stock;
    pool.source = fresh.source;
    pool.day = fresh.day;
    pool.batches = fresh.batches;
    pool.pass = fresh.pass;
    pool.isRead = fresh.isRead;
    pool.remembered = fresh.remembered;

    const ids = pool.stock.map(function(p) { return p.id; });
    const listed = new Set(ids);
    const last = before.find(function(p) { return listed.has(p.id); });
    const at = last ? ids.indexOf(last.id) + 1 : 0;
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
    // After an error the same batch is asked for again.
    fetch(reader, function(err) {
        if (err) {
            callback(err);
            return;
        }
        // A list held whole is so again before it takes the place.
        const isMore = !reader.isRead && reader.pass !== null && reader.pass.length > 0;
        if (isMore && reader.batches < READS_MAX) {
            _readOn(pool, callback);
            return;
        }
        pool.reader = null;
        _replace(pool, reader);
        callback(null);
    });
}

// Too large to hold, and all of it has come in one answer, e.g. an album up to Immich v2: read
// anew, the walk goes on behind the photo given last. One read in several batches begins anew
// after its last, else what is left of that one would not be shown.
function _isWholeAtOnce(pool) {
    return !pool.isRead && pool.batches === 1 && pool.source !== null && !Source.hasMore(pool.source);
}

// Whether a reading beside the list goes on, or is due and may begin.
function isReading(pool) {
    return pool.reader !== null || pool.isDue && (pool.isRead || _isWholeAtOnce(pool));
}

// Whether that reading has brought a batch: then no round need wait for it.
function goesOn(pool) {
    return pool.reader !== null && pool.reader.batches > 0;
}

// Goes on with it. callback(error)
function resume(pool, callback) {
    if (pool.reader === null) {
        pool.reader = make(pool.kind, pool.settings);
        pool.isDue = false;
    }
    _readOn(pool, callback);
}

// A list under way is not read anew yet: what came new is looked for at once.
function lookForNew(pool) {
    if (!pool.isRead && pool.source !== null) {
        Source.lookForNew(pool.source);
    }
}

// The list is asked for anew, see above.
function renew(pool) {
    // Without a batch nothing was read which could be old.
    pool.isDue = pool.batches > 0;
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
        pool.batches = 0;
        pool.reader = null;
        pool.source = null;
    }
}
