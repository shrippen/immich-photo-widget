.pragma library
.import "ErrorKinds.js" as Errors
.import "Period.js" as Period
.import "PhotoSource.js" as Source
.import "SourcePool.js" as Pool

// Several sources as one, with the functions of PhotoSource. A single one is passed on as it is.
// A mix goes in rounds. Each source gives the same share of a round, as much as the smallest one
// has (at least MIN_SHARE, at most the count), spread evenly. A round waits for no slow source.
//
//   recent (30)     r1 r2 r3 r4 r5 | r6 ...
//   album  (5)      a1 a2 a3 a4 a5 | a1 ...
//   round           r1 a1 r2 a2 r3 a3 r4 a4 r5 a5

// Photos per source and round where all photos are wanted
const ALL_SHARE = 50;
// Else a source with one photo would bring it every other time.
var MIN_SHARE = 5;
// The most batches one source reads for one round, e.g. where all of them are hidden
const MAX_FILLS = 5;
// How long a round waits for a source once another has something to show
const GRACE_MS = 2000;
// How long a source which failed is left alone
const RETRY_MS = 300000;
// Before an id of a mix, e.g. "album:1a2b"
const PREFIX = /^[a-z]+:/;

// The setting as the widget names it, e.g. "album recent" -> "recent album"
function canonical(text) {
    return Source.kinds(text).join(" ");
}

// The chosen ids of all chosen sources; in a mix each tells whose it is.
function ids(text, settings) {
    const kinds = Source.kinds(text);
    if (kinds.length === 1) {
        return Source.chosen(kinds[0], settings);
    }
    return kinds.reduce(function(all, kind) {
        return all.concat(Source.chosen(kind, settings).map(function(id) { return kind + ":" + id; }));
    }, []);
}

function _idsOf(kind, mixed) {
    return mixed.filter(function(id) { return id.startsWith(kind + ":"); })
                .map(function(id) { return id.slice(kind.length + 1); });
}

// The kinds which have what they need
function _complete(kinds, chosen) {
    return kinds.filter(function(kind) {
        return Source.row(kind).pick.settings.length === 0
               || (kinds.length === 1 ? chosen : _idsOf(kind, chosen)).length > 0;
    });
}

// The error while no chosen source has what it needs
function missing(text, chosen) {
    const kinds = Source.kinds(text);
    return _complete(kinds, chosen).length > 0 ? Errors.ErrorKind.NONE : Source.row(kinds[0]).missing;
}

function wordOf(chosen) {
    return Source.wordOf(chosen.map(function(id) { return id.replace(PREFIX, ""); }));
}

function isMix(source) {
    return source.parts !== undefined;
}

// settings: as of PhotoSource.open, kind and ids as above; for the deadlines of the sources
//           guard(callback) and later(ms, callback), both optional, and retryMs
function open(settings) {
    const kinds = Source.kinds(settings.kind);
    if (kinds.length === 1) {
        return Source.open(Object.assign({}, settings, { kind: kinds[0] }));
    }

    const hasMemories = kinds.includes(Source.Kind.MEMORIES);
    const isLimited = Period.isLimited(settings.period, settings.inSeason)
                      && kinds.some(function(kind) { return kind !== Source.Kind.MEMORIES; });
    return {
        settings: settings,
        parts: _complete(kinds, settings.ids).map(function(kind) {
            return Pool.make(kind, Object.assign({}, settings, { kind: kind, ids: _idsOf(kind, settings.ids) }));
        }),
        // Kept photos the list does not name are left out by chance, as with a random one.
        random: true,
        day: hasMemories ? Source.dayOf(new Date()) : "",
        remembered: [],
        limited: isLimited,
        // The errors since the last round, for the log
        failures: [],
        hidden: [],
        isRenewing: false,
        // The round being put together, told of each answer
        wake: null,
        turn: 0
    };
}

// Asks the sources for their photos anew with the next round.
function renew(source) {
    source.isRenewing = true;
}

function cancel(source) {
    if (!isMix(source)) {
        Source.cancel(source);
        return;
    }
    source.turn++;
    source.wake = null;
    source.parts.forEach(Pool.cancel);
}

// See PhotoSource; the sources of a mix look as their lists are renewed.
function lookForNew(source) {
    if (!isMix(source)) {
        Source.lookForNew(source);
    }
}

// A photo which is gone or archived leaves the stock of every source.
function drop(source, assetId) {
    if (isMix(source)) {
        source.parts.forEach(function(part) { Pool.drop(part, assetId); });
    }
}

function hasMore(source) {
    return isMix(source) ? source.parts.length > 0 : Source.hasMore(source);
}

// See PhotoSource; a mix counts as random.
function isUnderWay(source, batches) {
    return Source.isUnderWay(source, batches);
}

function isComplete(source) {
    return !isMix(source) && Source.isComplete(source);
}

function emptyKind(source) {
    if (!isMix(source)) {
        return Source.emptyKind(source);
    }
    return source.limited ? Errors.ErrorKind.OUT_OF_PERIOD : Errors.ErrorKind.EMPTY;
}

// As many as the smallest source has, within the bounds
function _share(source, hidden) {
    const most = source.settings.count || ALL_SHARE;
    const sizes = source.parts.map(function(part) { return Pool.size(part, hidden); })
                              .filter(function(size) { return size > 0; });
    return Math.min(most, Math.max(MIN_SHARE, Math.min(...sizes)));
}

// What each source gives to the next round. A photo of several counts for the smallest.
function _plan(source, hidden) {
    const share = _share(source, hidden);
    const sizes = source.parts.map(function(part) { return Pool.size(part, hidden); });
    const order = source.parts.map(function(part, at) { return at; }).sort(function(a, b) {
        return sizes[a] === sizes[b] ? a - b : sizes[a] - sizes[b];
    });

    const used = {};
    const takes = [];
    order.forEach(function(at) {
        takes[at] = Pool.draw(source.parts[at], share, used, hidden);
    });
    return { share: share, takes: takes };
}

// Spreads each list evenly over the whole, e.g. [1 2 3 4] and [a b] -> 1 a 2 3 b 4
function _spread(lists) {
    const placed = [];
    lists.forEach(function(list, at) {
        list.forEach(function(photo, i) {
            placed.push({ photo: photo, place: (i + 0.5) / list.length, at: at });
        });
    });
    placed.sort(function(a, b) { return a.place - b.place || a.at - b.at; });
    return placed.map(function(p) { return p.photo; });
}

// Starts what a part needs for this round.
function _ask(source, part, isShort) {
    if (part.isBusy || part.error !== null) {
        return;
    }
    const isDone = function(err) {
        Pool.settle(part, err);
        if (err) {
            source.failures.push(err);
        }
        if (source.wake !== null) {
            source.wake();
        }
    };
    // What the round is short of comes first.
    if (isShort && !part.isRead && part.fills < MAX_FILLS) {
        part.isBusy = true;
        part.fills++;
        Pool.fetch(part, isDone);
    } else if (Pool.isReading(part) && part.reads < Pool.ROUND_READS) {
        part.isBusy = true;
        // The round waits for a reading to start; while it goes on, it takes the list there is.
        part.isSlow = Pool.goesOn(part);
        Pool.resume(part, isDone);
    }
}

// Gets the parts ready for a new round.
function _prepare(source) {
    const today = Source.dayOf(new Date());
    const retry = source.settings.retryMs || RETRY_MS;
    const isEmpty = source.parts.every(function(part) { return part.stock.length === 0; });
    source.parts.forEach(function(part, at) {
        // Where a period or season limits the photos, its bounds move on with the days.
        if (part.day !== "" && part.day !== today && (source.limited || source.day !== "")) {
            Pool.cancel(part);
            source.parts[at] = part = Pool.make(part.kind, part.settings);
        }
        part.fills = 0;
        part.reads = 0;
        if (source.isRenewing) {
            Pool.renew(part);
            Pool.lookForNew(part);
        }
        // With nothing to show, or after a while, a failed one is asked again.
        if (source.isRenewing || isEmpty || Date.now() - part.failedAt >= retry) {
            part.error = null;
        }
    });
    source.isRenewing = false;
}

// { id: album } of the photos the chosen albums have: another source may bring the same photo.
function _albumsOf(source) {
    const albums = {};
    source.parts.filter(function(part) { return part.kind === Source.Kind.ALBUM; }).forEach(function(part) {
        part.stock.forEach(function(p) { albums[p.id] = p.album; });
    });
    return albums;
}

// The round of the plan, or the error where no part has anything.
function _deliver(source, hidden, callback) {
    let plan = _plan(source, hidden);
    // Where all are hidden they come along, so the widget can say so.
    if (plan.takes.every(function(take) { return take.photos.length === 0; })) {
        plan = _plan(source, []);
    }
    const albums = _albumsOf(source);
    const lists = plan.takes.map(function(take, at) {
        take.move();
        const kind = source.parts[at].kind;
        const photos = take.photos.map(function(p) { return Object.assign({}, p, { from: kind, album: p.album || albums[p.id] }); });
        return source.settings.shuffle ? Source.shuffled(photos) : photos;
    });
    source.parts.forEach(function(part) {
        part.isSlow = part.isBusy;
        if (part.kind === Source.Kind.MEMORIES) {
            source.remembered = part.remembered;
        }
    });

    const batch = _spread(lists);
    const errors = source.failures;
    source.failures = [];
    const broken = source.parts.map(function(part) { return part.error; }).filter(Boolean);
    if (batch.length === 0 && broken.length > 0) {
        // Where the server is away, say that rather than what one source lacks.
        const outage = broken.find(function(e) { return Errors.isOutage(e.kind); });
        callback(outage || broken[0], null);
        return;
    }
    source.failures = errors;
    callback(null, batch);
    source.failures = [];
}

// callback(error, photos), as of PhotoSource. One source in trouble does not stop the others.
// hidden: ids left out of a mix
function nextBatch(source, callback, hidden = []) {
    if (!isMix(source)) {
        Source.nextBatch(source, callback);
        return;
    }

    const turn = ++source.turn;
    const later = source.settings.later;
    let isLate = false;
    let isTimed = false;
    _prepare(source);

    const step = function() {
        if (turn !== source.turn) {
            return;
        }
        const plan = _plan(source, hidden);
        source.parts.forEach(function(part, at) {
            // An answer at once has run step() again: that one goes on.
            if (source.wake === step) {
                _ask(source, part, plan.takes[at].photos.length < plan.share);
            }
        });
        if (source.wake !== step) {
            return;
        }
        const hasSome = plan.takes.some(function(take) { return take.photos.length > 0; });
        const isAwaited = source.parts.some(function(part) {
            return part.isBusy && !(hasSome && (isLate || part.isSlow));
        });
        if (isAwaited) {
            if (later && !isTimed && hasSome) {
                isTimed = true;
                later(GRACE_MS, function() {
                    isLate = true;
                    if (source.wake === step) {
                        step();
                    }
                });
            }
            return;
        }
        source.wake = null;
        _deliver(source, hidden, callback);
    };
    source.wake = step;
    step();
}
