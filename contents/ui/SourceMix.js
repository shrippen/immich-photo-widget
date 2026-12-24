.pragma library
.import "ErrorKinds.js" as Errors
.import "PhotoSource.js" as Source

// Several sources as one, with the functions of PhotoSource. A single one is passed on as it is.
// A mix goes in rounds, and in each round every source gives as many photos, spread evenly:
//
//   recent (large)  r1 r2 r3 r4 ...  goes on in the next round
//   album  (small)  a1 a2            begins again
//   round           r1 a1 r2 r3 a2 r4

// Photos per source and round where all photos are wanted
const ALL_SHARE = 50;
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

// settings: as of PhotoSource.open, kind and ids as above
function open(settings) {
    const kinds = Source.kinds(settings.kind);
    if (kinds.length === 1) {
        return Source.open(Object.assign({}, settings, { kind: kinds[0] }));
    }

    const hasMemories = kinds.includes(Source.Kind.MEMORIES);
    return {
        settings: settings,
        parts: _complete(kinds, settings.ids).map(function(kind) {
            const own = Object.assign({}, settings, { kind: kind, ids: _idsOf(kind, settings.ids) });
            // source: opened when first asked, on `day`; waiting: photos for the coming rounds
            return { kind: kind, settings: own, source: null, day: "", waiting: [], seen: {}, isFresh: false };
        }),
        // Kept photos the list does not name are left out by chance, as with a random one.
        random: true,
        day: hasMemories ? Source.dayOf(new Date()) : "",
        remembered: [],
        limited: false,
        // The errors of the last round which did not stop it, for the log
        failures: [],
        isRenewing: false,
        turn: 0
    };
}

// Asks the sources for their newest photos again with the next round.
function renew(source) {
    source.isRenewing = true;
}

function cancel(source) {
    if (!isMix(source)) {
        Source.cancel(source);
        return;
    }
    source.turn++;
    source.parts.forEach(function(part) {
        if (part.source !== null) {
            Source.cancel(part.source);
        }
    });
}

function hasMore(source) {
    return isMix(source) ? source.parts.length > 0 : Source.hasMore(source);
}

function isComplete(source) {
    return !isMix(source) && Source.isComplete(source);
}

function emptyKind(source) {
    if (!isMix(source)) {
        return Source.emptyKind(source);
    }
    const isLimited = source.parts.some(function(p) { return p.source !== null && p.source.limited; });
    return isLimited ? Errors.ErrorKind.OUT_OF_PERIOD : Errors.ErrorKind.EMPTY;
}

// Where a period or season limits the photos, its bounds move on with the days.
function _expire(part) {
    if (part.source !== null && part.source.limited && part.day !== Source.dayOf(new Date())) {
        part.source = null;
        part.waiting = [];
    }
}

function _openPart(part) {
    const settings = part.settings;
    const isSmart = Source.row(part.kind).reading === Source.Reading.SMART;
    // Themes keep to their best matches, all of which a round can draw from.
    const source = Source.open(isSmart ? Object.assign({}, settings, { count: null }) : settings);
    // A large source goes on page by page.
    source.single = isSmart;
    source.standsIn = false;
    return source;
}

// Adds what is new to the waiting photos, in front or behind; returns how many.
function _queue(part, photos, place) {
    const known = {};
    part.waiting.forEach(function(p) { known[p.id] = true; });
    const added = photos.filter(function(p) { return !known[p.id]; });
    added.forEach(function(p) { part.seen[p.id] = true; });
    part.waiting = place === Place.FRONT ? added.concat(part.waiting) : part.waiting.concat(added);
    return added.length;
}

var Place = {
    FRONT: "front",
    BACK: "back"
};

// Reads until the part has `share` photos waiting, or no more. callback(error)
function _fill(part, share, callback) {
    if (part.waiting.length >= share) {
        callback(null);
        return;
    }
    if (part.source === null || !Source.hasMore(part.source)) {
        // Begins again, once a round.
        if (part.isFresh) {
            callback(null);
            return;
        }
        part.source = _openPart(part);
        part.day = Source.dayOf(new Date());
        part.isFresh = true;
    }
    Source.nextBatch(part.source, function(err, photos) {
        if (err || _queue(part, photos, Place.BACK) === 0) {
            callback(err);
            return;
        }
        _fill(part, share, callback);
    });
}

// Puts photos that are new since the part began before the waiting ones.
function _renew(part, callback) {
    const reading = Source.row(part.kind).reading;
    const isListed = reading === Source.Reading.PAGES || reading === Source.Reading.ALBUM;
    if (!isListed || part.source === null || part.source.random) {
        callback();
        return;
    }
    Source.nextBatch(_openPart(part), function(err, photos) {
        if (!err) {
            _queue(part, photos.filter(function(p) { return !part.seen[p.id]; }), Place.FRONT);
        }
        callback();
    });
}

// The photos of one part for this round, none of `used`, which gets theirs.
function _take(part, share, used) {
    const taken = [];
    while (taken.length < share && part.waiting.length > 0) {
        const photo = part.waiting.shift();
        if (!used[photo.id]) {
            used[photo.id] = true;
            photo.from = part.kind;
            taken.push(photo);
        }
    }
    return taken;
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

function _round(source, errors, callback) {
    const share = source.settings.count || ALL_SHARE;
    const used = {};
    const lists = source.parts.map(function(part) {
        const taken = _take(part, share, used);
        return source.settings.shuffle ? Source.shuffled(taken) : taken;
    });
    const batch = _spread(lists);
    source.parts.forEach(function(part) {
        if (part.kind === Source.Kind.MEMORIES && part.source !== null) {
            source.remembered = part.source.remembered;
        }
    });
    if (batch.length === 0 && errors.length > 0) {
        // Where the server is away, say that rather than what one source lacks.
        const outage = errors.find(function(e) { return Errors.isOutage(e.kind); });
        callback(outage || errors[0], null);
        return;
    }
    source.failures = errors;
    callback(null, batch);
}

// callback(error, photos), as of PhotoSource. One source in trouble does not stop the others.
function nextBatch(source, callback) {
    if (!isMix(source)) {
        Source.nextBatch(source, callback);
        return;
    }

    const turn = ++source.turn;
    const isRenewing = source.isRenewing;
    const errors = [];
    let waiting = source.parts.length;
    const arrived = function(err) {
        if (turn !== source.turn) {
            return;
        }
        if (err) {
            errors.push(err);
        }
        if (--waiting === 0) {
            source.isRenewing = false;
            _round(source, errors, callback);
        }
    };
    source.parts.forEach(function(part) {
        part.isFresh = false;
        _expire(part);
        const fill = function() { _fill(part, source.settings.count || ALL_SHARE, arrived); };
        if (isRenewing) {
            _renew(part, fill);
            return;
        }
        fill();
    });
}
