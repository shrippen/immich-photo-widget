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
    const first = start === null ? oldestYear : start.getFullYear();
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

function _pick(slices, asked) {
    const open = slices.filter(function(s) { return !s.done && !asked.includes(s); });
    for (let i = open.length - 1; i > 0; i--) {
        const j = Math.floor(Math.random() * (i + 1));
        [open[i], open[j]] = [open[j], open[i]];
    }
    return open.slice(0, YEARS_PER_BATCH);
}

// As many from each list as from the others, at most `most`.
function _even(lists, most) {
    const found = [];
    const longest = Math.max(0, ...lists.map(function(list) { return list.length; }));
    for (let i = 0; i < longest; i++) {
        lists.forEach(function(list) {
            if (i < list.length && found.length < most) {
                found.push(list[i]);
            }
        });
    }
    return found;
}

// Reads the next photos of one stream which is limited: of a few years picked at random, and of
// further ones while those have none.
// slices: [{ limits, next, done }]; ask(limits, next, callback(err, { photos, next, done }))
// most: how many photos are wanted, evenly from the years
// callback(err, { photos, apply() }); apply() moves the slices on.
function read(slices, ask, most, callback) {
    const asked = [];
    const answers = [];
    const lists = [];

    function step() {
        const picked = _pick(slices, asked);
        let waiting = picked.length;
        let error = null;
        if (waiting === 0 || lists.some(function(list) { return list.length > 0; })) {
            callback(null, { photos: _even(lists, most), apply: function() {
                answers.forEach(function(a) { Object.assign(a.slice, a.state); });
            } });
            return;
        }

        picked.forEach(function(slice) {
            asked.push(slice);
            ask(slice.limits, slice.next, function(err, answer) {
                if (err) {
                    error = err;
                } else {
                    lists.push(answer.photos);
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
