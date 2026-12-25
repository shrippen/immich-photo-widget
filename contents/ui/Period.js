.pragma library

// Limits by the time a photo was taken: a period back from today, and the season, i.e. the weeks
// around today's date in every year of the period.
//
//   all years   ──|..[###]........[###]........[###]..|── today     with the season
//   last year                              ──|########|── today     without it

var Span = {
    ALL: "all",
    YEAR: "year",
    FIVE: "fiveYears"
};

// How far back a span goes, in years
const YEARS = { year: 1, fiveYears: 5 };
// Before and after today's date: about six weeks
const SEASON_DAYS = 42;
const DAY_MS = 86400000;
// The most requests a stream makes at once for a season, one per year
const YEARS_PER_BATCH = 5;

function isLimited(period, inSeason) {
    return inSeason === true || YEARS[period] !== undefined;
}

// When the period begins, or null for all years
function _start(period, now) {
    const back = YEARS[period];
    return back === undefined ? null : new Date(now.getFullYear() - back, now.getMonth(), now.getDate());
}

// Whether the years of the season are only known with the oldest photo.
function needsOldest(period, inSeason) {
    return inSeason === true && YEARS[period] === undefined;
}

// The bounds to search within, as the search takes them. A season has one per year from
// `oldestYear` on, or from the start of the period.
function ranges(period, inSeason, now, oldestYear) {
    const start = _start(period, now);
    if (!inSeason) {
        return start === null ? [] : [{ takenAfter: start.toISOString() }];
    }

    const found = [];
    // The season around New Year reaches into the year before and after.
    const first = (start === null ? oldestYear : start.getFullYear()) - 1;
    for (let year = first; year <= now.getFullYear() + 1; year++) {
        const middle = new Date(year, now.getMonth(), now.getDate()).getTime();
        const after = Math.max(middle - SEASON_DAYS * DAY_MS, start === null ? -Infinity : start.getTime());
        const before = Math.min(middle + SEASON_DAYS * DAY_MS, now.getTime());
        if (after < before) {
            found.push({ takenAfter: new Date(after).toISOString(),
                         takenBefore: new Date(before).toISOString() });
        }
    }
    return found;
}

// For a list the server cannot limit. taken: localDateTime, e.g. "2019-06-15T14:00:00.000Z"
function matches(taken, period, inSeason, now) {
    const day = new Date(String(taken).slice(0, 10) + "T00:00:00");
    const start = _start(period, now);
    if (isNaN(day.getTime()) || start !== null && day < start) {
        return false;
    }
    if (!inSeason) {
        return true;
    }
    return [-1, 0, 1].some(function(offset) {
        const middle = new Date(day.getFullYear() + offset, now.getMonth(), now.getDate());
        return Math.abs(day.getTime() - middle.getTime()) <= SEASON_DAYS * DAY_MS;
    });
}

// A number out of a text, the same every time
function _hash(text) {
    let hash = 0;
    for (let i = 0; i < text.length; i++) {
        hash = (Math.imul(hash, 31) + text.charCodeAt(i)) | 0;
    }
    // Stirred, so texts which differ at the end do not sort by it
    hash = Math.imul(hash ^ hash >>> 16, 0x45d9f3b);
    return (hash ^ hash >>> 16) >>> 0;
}

// The slices in an order by chance which the seed decides
function ordered(slices, seed) {
    const places = slices.map(function(slice, at) { return { slice: slice, place: _hash(seed + ":" + at) }; });
    places.sort(function(a, b) { return a.place - b.place; });
    return places.map(function(p) { return p.slice; });
}

// Slots for the requests of a season: at most `most` of them at a time
function slots(most = YEARS_PER_BATCH) {
    return { most: most, busy: 0, waiting: [] };
}

// Runs task(release) once a slot is free.
function queue(slots, task) {
    slots.waiting.push(task);
    _drain(slots);
}

function _drain(slots) {
    while (slots.busy < slots.most && slots.waiting.length > 0) {
        slots.busy++;
        slots.waiting.shift()(function() {
            slots.busy--;
            _drain(slots);
        });
    }
}

// As many from each list as from the others, at most `most`.
function inTurns(lists, most) {
    const found = [];
    const full = lists.filter(Boolean);
    const longest = Math.max(0, ...full.map(function(list) { return list.length; }));
    for (let i = 0; i < longest; i++) {
        full.forEach(function(list) {
            if (i < list.length && found.length < most) {
                found.push(list[i]);
            }
        });
    }
    return found;
}

// Reads the next photos of one stream which is limited: of the next few years in the order of the
// slices, and of further ones until there are `most`, or any where no number is wanted.
// slices: [{ limits, next, done }]; ask(limits, next, callback(err, { photos, next, done }))
// callback(err, { photos, isCut, asked (slices), apply() }); apply() moves the slices on.
function read(slices, ask, most, callback) {
    const asked = [];
    const answers = [];
    const lists = [];
    let found = 0;

    function step() {
        const picked = slices.filter(function(s) { return !s.done && !asked.includes(s); })
                             .slice(0, YEARS_PER_BATCH);
        let waiting = picked.length;
        let error = null;
        const isEnough = most === Infinity ? found > 0 : found >= most;
        if (waiting === 0 || isEnough) {
            callback(null, { photos: inTurns(lists, most), isCut: found > most, asked: asked,
                             apply: function() {
                answers.forEach(function(a) { Object.assign(a.slice, a.state); });
            } });
            return;
        }

        picked.forEach(function(slice) {
            const at = asked.push(slice) - 1;
            ask(slice.limits, slice.next, function(err, answer) {
                if (err) {
                    error = err;
                } else {
                    found += answer.photos.length;
                    lists[at] = answer.photos;
                    answers.push({ slice: slice, state: { next: answer.next, done: answer.done } });
                }
                if (--waiting > 0) {
                    return;
                }
                if (error) {
                    callback(error, null);
                    return;
                }
                step();
            });
        });
    }

    step();
}
