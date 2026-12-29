.pragma library
.import "Choice.js" as Choice
.import "ErrorKinds.js" as Errors
.import "ImmichApi.js" as API
.import "Period.js" as Period
.import "Permissions.js" as Permissions
.import "Themes.js" as Themes

// Turns the chosen source into batches of photos, so a library of any size stays small in
// memory. A source is a list of streams, one per album, person or theme; each batch takes the
// next page of every stream.
//
//   settings ──open()──► source { streams } ──nextBatch()──► photos, again and again

var Kind = {
    RECENT: "recent",
    FAVORITES: "favorites",
    RANDOM: "random",
    MEMORIES: "memories",
    ALBUM: "album",
    PEOPLE: "people",
    THEMES: "themes"
};

// What a source lets the user choose. SourceChoice.qml has what to choose from for each.
//   settings      the names of the settings that hold the choice
//   read(values)  the chosen ids, from what has those settings as properties
var Pick = {
    NONE: { settings: [], read: function() { return []; } },
    ALBUM: {
        settings: ["albumId", "albumName"],
        read: function(values) { return Choice.ids(values.albumId || ""); }
    },
    PERSON: {
        settings: ["personId", "personName"],
        read: function(values) { return Choice.ids(values.personId || ""); }
    },
    THEMES: {
        settings: ["themes", "themeWord"],
        read: function(values) { return Themes.chosen(values.themes || "", values.themeWord || ""); }
    }
};

// How the photos of a source are read: page by page, as random picks, an album as a whole,
// what Immich remembers for today, or the best matches of a search by picture content.
var Reading = {
    PAGES: "pages",
    RANDOM: "random",
    ALBUM: "album",
    MEMORIES: "memories",
    SMART: "smart"
};

// One row per source, in the order of the settings:
//   filters(ids)  one search filter per stream
//   reading       see Reading
//   pick          see Pick
//   missing       the error while nothing is chosen
//   empty         the error when the source has no photo
//   canBeGone     whether the server may lose what was chosen
//   right         what the key needs for the choice, beyond what every source needs; "": nothing
var SOURCES = [
    {
        kind: Kind.RECENT,
        filters: function() { return [{}]; },
        reading: Reading.PAGES,
        pick: Pick.NONE,
        missing: Errors.ErrorKind.NONE,
        empty: Errors.ErrorKind.EMPTY,
        canBeGone: false,
        right: ""
    },
    {
        kind: Kind.FAVORITES,
        filters: function() { return [{ isFavorite: true }]; },
        reading: Reading.PAGES,
        pick: Pick.NONE,
        missing: Errors.ErrorKind.NONE,
        empty: Errors.ErrorKind.EMPTY,
        canBeGone: false,
        right: ""
    },
    {
        kind: Kind.RANDOM,
        filters: function() { return [{}]; },
        reading: Reading.RANDOM,
        pick: Pick.NONE,
        missing: Errors.ErrorKind.NONE,
        empty: Errors.ErrorKind.EMPTY,
        canBeGone: false,
        right: ""
    },
    {
        kind: Kind.MEMORIES,
        // For the newest photos, shown on a day without any to remember.
        filters: function() { return [{}]; },
        reading: Reading.MEMORIES,
        pick: Pick.NONE,
        missing: Errors.ErrorKind.NONE,
        empty: Errors.ErrorKind.EMPTY,
        canBeGone: false,
        right: Permissions.Right.MEMORIES
    },
    {
        kind: Kind.ALBUM,
        filters: function(ids) { return ids.map(function(id) { return { albumIds: [id] }; }); },
        reading: Reading.ALBUM,
        pick: Pick.ALBUM,
        missing: Errors.ErrorKind.NO_ALBUM,
        empty: Errors.ErrorKind.EMPTY,
        canBeGone: true,
        right: Permissions.Right.ALBUMS
    },
    {
        kind: Kind.PEOPLE,
        // One stream each: several ids in one search mean "all of them in one photo".
        filters: function(ids) { return ids.map(function(id) { return { personIds: [id] }; }); },
        reading: Reading.PAGES,
        pick: Pick.PERSON,
        missing: Errors.ErrorKind.NO_PERSON,
        empty: Errors.ErrorKind.EMPTY,
        canBeGone: true,
        right: Permissions.Right.PEOPLE
    },
    {
        kind: Kind.THEMES,
        filters: function(ids) { return ids.map(Themes.filter); },
        reading: Reading.SMART,
        pick: Pick.THEMES,
        missing: Errors.ErrorKind.NO_THEME,
        empty: Errors.ErrorKind.NO_MATCH,
        canBeGone: false,
        right: ""
    }
];

const BATCH_SIZE = 250;
// The most photos of one theme. Immich ranks every photo and sets no limit: after its best come
// ever less fitting ones. As many as Immich itself sends where none is asked for.
const BEST_MATCHES = 100;
// The most new photos of one album a look for them brings
const NEW_SIZE = 50;
// The photos do not wait longer for that look: what it brings later comes with the next load.
const NEW_WAIT_MS = 3000;

// How the photos of several albums, people or themes follow each other in a batch
var Merge = {
    APPEND: "append",
    TURNS: "turns"
};

// The chosen sources, e.g. "album moon recent" -> ["recent", "album"]: in the order of the table, so
// the same mix is named the same. Nothing known counts as recent.
function kinds(text) {
    const words = String(text).split(" ");
    const known = SOURCES.map(function(source) { return source.kind; })
                         .filter(function(kind) { return words.includes(kind); });
    return known.length > 0 ? known : [Kind.RECENT];
}

// The setting with the source added, or taken out; the last one stays.
function toggle(text, kind) {
    const chosen = kinds(text);
    if (!chosen.includes(kind)) {
        return kinds(chosen.concat(kind).join(" ")).join(" ");
    }
    const left = chosen.filter(function(k) { return k !== kind; });
    return (left.length > 0 ? left : chosen).join(" ");
}

// The first chosen source which cannot be shown yet, or null:
// { kind, right: the right the key lacks for it, "" where only nothing is chosen }
function unready(values, lacking) {
    for (const kind of kinds(values.contentSource)) {
        const source = row(kind);
        if (lacking.includes(source.right)) {
            return { kind: kind, right: source.right };
        }
        if (source.pick.settings.length > 0 && source.pick.read(values).length === 0) {
            return { kind: kind, right: "" };
        }
    }
    return null;
}

// The row of a source; an unknown one, e.g. a typo in the config file, counts as recent.
function row(kind) {
    return SOURCES.find(function(source) { return source.kind === kind; }) || SOURCES[0];
}

// The settings of each choice, e.g. [["albumId", "albumName"], …]
function picks() {
    return SOURCES.map(function(source) { return source.pick.settings; })
                  .filter(function(settings) { return settings.length > 0; });
}

// Source and choices out of what has the settings as properties, e.g. a page with prefix "cfg_"
function valuesOf(settings, prefix = "") {
    const values = {};
    ["contentSource"].concat(...picks()).forEach(function(name) {
        values[name] = settings[prefix + name];
    });
    return values;
}

// The chosen ids of a source
function chosen(kind, settings) {
    return row(kind).pick.read(settings);
}

// The word of one's own among the chosen ids, "" without one
function wordOf(ids) {
    // Only where nothing else is searched for, so a message can name it.
    return ids.length === 1 ? Themes.word(ids) : "";
}

// The day on this computer's calendar, not the one of UTC, e.g. "2026-12-24"
function dayOf(date) {
    return Qt.formatDate(date, "yyyy-MM-dd");
}

// The error for a source that answered and has no photo
function emptyKind(source) {
    return source.limited ? Errors.ErrorKind.OUT_OF_PERIOD : row(source.settings.kind).empty;
}

// Whether the source is of an earlier day; only what Immich remembers has one.
function isOutdated(source) {
    return source.day !== "" && source.day !== dayOf(new Date());
}

// How many photos one request asks for. All photos of a season come in small pages, one for each of
// a few years; a count asks each year for all of it, as the others may have none, see _searchWithin.
function _sizeOf(source, settings) {
    const count = settings.count;
    let size = count === null || source.reading === Reading.ALBUM ? BATCH_SIZE : count;
    if (source.reading === Reading.SMART) {
        size = Math.min(count || BEST_MATCHES, BEST_MATCHES);
    }
    const isSeason = count === null && settings.inSeason === true && source.reading !== Reading.MEMORIES;
    return isSeason ? Math.ceil(size / Period.YEARS_PER_BATCH) : size;
}

// settings: { server, key, kind, ids, count (null: all photos), shuffle, hidden (ids, optional),
//             period and inSeason (optional), see Period,
//             seed (optional): picks the years of a season, the same for the same seed and day,
//             slots (optional, Period.slots(most)): bounds the requests of a season at a time,
//             guard (optional, guard(callback)): a deadline for each of those, merge (optional),
//             news (optional), see NewPhotos.qml }
function open(settings) {
    const source = row(settings.kind);
    const isAlbum = source.reading === Reading.ALBUM;
    // Only the best are wanted: one page, never random ones.
    const isSmart = source.reading === Reading.SMART;
    const wantsAll = !isSmart && (settings.count === null || isAlbum);
    const isRandom = source.reading === Reading.RANDOM || (settings.shuffle && wantsAll);

    return {
        settings: settings,
        random: isRandom,
        // What Immich remembers is of its years already.
        limited: source.reading !== Reading.MEMORIES
                 && Period.isLimited(settings.period, settings.inSeason),
        // The newest photos stand in for a day without any to remember.
        standsIn: true,
        day: source.reading === Reading.MEMORIES ? dayOf(new Date()) : "",
        // The ids of that day's memories, none where the newest photos stand in.
        remembered: [],
        // One page of `count` photos, or pages until the end.
        single: !wantsAll && !isRandom,
        // Counts the batches asked for; the answer to an earlier one is dropped.
        turn: 0,
        askedNew: false,
        newsAge: settings.news ? settings.news.age : 0,
        slots: settings.slots || Period.slots(),
        size: _sizeOf(source, settings),
        streams: source.filters(settings.ids).map(function(filter) {
            return { filter: filter, next: null, done: false, tried: false, slices: null };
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

// Whether a list of so many batches is left in place until its end: a new one would lose the
// place in a large library or among random photos.
function isUnderWay(source, batches) {
    return source.random || batches > 1;
}

// Streams change only when a batch arrived.
function _hasStarted(source) {
    return source.streams.some(function(s) { return s.done || s.tried; });
}

// Whether the batches so far have named every photo of the choice.
function isComplete(source) {
    return !source.random && source.streams.every(function(s) { return s.done && s.next === null; });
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

// One request. callback(error, { photos, next, done })
function _ask(source, filter, next, callback) {
    const s = source.settings;
    if (source.random) {
        API.searchRandom(s.server, s.key, filter, source.size, function(err, photos) {
            callback(err, err ? null : { photos: photos, next: null, done: photos.length === 0 });
        });
        return;
    }

    const read = function(err, page) {
        if (err) {
            callback(err, null);
            return;
        }
        callback(null, { photos: page.photos, next: page.next,
                         done: source.single || page.next === null });
    };
    if (row(s.kind).reading === Reading.SMART) {
        API.searchSmart(s.server, s.key, filter, source.size, read);
        return;
    }
    API.searchPage(s.server, s.key, filter, source.size, next, read);
}

function _search(source, stream, callback) {
    if (source.limited) {
        _searchWithin(source, stream, callback);
        return;
    }
    _ask(source, stream.filter, stream.next, function(err, answer) {
        callback(err, err ? null : _step(stream, answer.photos,
                                         { tried: true, next: answer.next, done: answer.done }));
    });
}

// Runs request(done) when a slot is free. callback(error, answer), not for a dropped batch.
function _queued(source, request, callback) {
    const turn = source.turn;
    const guard = source.settings.guard;
    Period.queue(source.slots, function(release) {
        if (turn !== source.turn) {
            release();
            return;
        }
        const done = function(err, answer) {
            release();
            callback(err, answer);
        };
        request(guard ? guard(done) : done);
    });
}

// The year of the oldest photo of a stream, this year where it has none.
function _oldestYear(source, stream, callback) {
    const s = source.settings;
    const filter = Object.assign({ order: "asc" }, stream.filter);
    delete filter.query;
    delete filter.language;
    const read = function(err, page) {
        const oldest = !err && page.photos.length > 0 ? page.photos[0].localDateTime : "";
        callback(err, parseInt(oldest, 10) || new Date().getFullYear());
    };
    _queued(source, function(done) {
        API.searchPage(s.server, s.key, filter, 1, null, done);
    }, read);
}

// The bounds of the stream, asked for once.
function _sliced(source, stream, callback) {
    const s = source.settings;
    if (stream.slices !== null) {
        callback(null, stream.slices);
        return;
    }
    const make = function(err, oldestYear) {
        if (err) {
            callback(err, null);
            return;
        }
        const slices = Period.ranges(s.period, s.inSeason, new Date(), oldestYear).map(function(limits) {
            return { limits: limits, next: null, done: false };
        });
        // The same years at every refresh; random photos pick anew each time.
        const seed = source.random ? String(Math.random()) : dayOf(new Date()) + (s.seed || "");
        stream.slices = Period.ordered(slices, seed);
        callback(null, stream.slices);
    };
    if (Period.needsOldest(s.period, s.inSeason)) {
        _oldestYear(source, stream, make);
        return;
    }
    make(null, 0);
}

function _searchWithin(source, stream, callback) {
    const turn = source.turn;
    _sliced(source, stream, function(err, slices) {
        if (turn !== source.turn || err) {
            callback(err, null);
            return;
        }
        const ask = function(limits, next, done) {
            _queued(source, function(answer) {
                _ask(source, Object.assign({}, stream.filter, limits), next, answer);
            }, done);
        };
        // A number is filled from as many years as it takes; an album is read as a whole.
        const isNumber = source.single
            || source.random && row(source.settings.kind).reading !== Reading.ALBUM;
        const most = isNumber && source.settings.count || Infinity;
        Period.read(slices, ask, most, function(readErr, read) {
            if (readErr) {
                callback(readErr, null);
                return;
            }
            // The newest first, as without a season.
            if (row(source.settings.kind).reading === Reading.PAGES && !source.random) {
                read.photos.sort(function(a, b) {
                    return String(b.localDateTime).localeCompare(String(a.localDateTime));
                });
            }
            callback(null, { photos: read.photos, move: function() {
                read.apply();
                // Random photos of the other years next, else it would be the same few each time.
                if (source.random) {
                    stream.slices = slices.filter(function(s) { return !read.asked.includes(s); })
                                          .concat(read.asked);
                }
                const isRead = slices.every(function(s) { return s.done; });
                // Cut to the count, or more behind a page: not all of the choice was named.
                const isAll = isRead && !read.isCut && slices.every(function(s) { return s.next === null; });
                // A count asks for one batch only, however many years are left.
                stream.done = isRead || source.single && read.photos.length > 0;
                stream.tried = true;
                stream.next = isAll ? null : {};
            } });
        });
    });
}

// A day without a photo to remember, or with all of them hidden, goes on as "recent" does.
function _remember(source, stream, callback) {
    const s = source.settings;
    source.remembered = [];
    API.memoryPhotos(s.server, s.key, source.day, function(err, photos) {
        if (err) {
            callback(err, null);
            return;
        }
        const hidden = s.hidden || [];
        if (source.standsIn && photos.every(function(p) { return hidden.includes(p.id); })) {
            _search(source, stream, callback);
            return;
        }
        source.remembered = photos.map(function(p) { return p.id; });
        callback(null, _step(stream, photos, { done: true }));
    });
}

function _readStream(source, stream, callback) {
    const s = source.settings;
    const reading = row(s.kind).reading;
    if (reading === Reading.MEMORIES && !stream.tried) {
        _remember(source, stream, callback);
        return;
    }
    if (reading !== Reading.ALBUM || stream.tried) {
        _search(source, stream, callback);
        return;
    }

    const albumId = stream.filter.albumIds[0];
    API.readAlbum(s.server, s.key, albumId, function(err, album) {
        // Gone or no longer shared: what was new there is not shown any more.
        if (s.news && (err ? err.kind === Errors.ErrorKind.GONE : !album.shared)) {
            s.news.learn(albumId, "", []);
        }
        if (err) {
            callback(err, null);
            return;
        }
        // Only a shared album has news; its own list, where there is one, tells them.
        stream.album = album.name;
        stream.shared = album.shared ? { id: albumId, name: album.name, photos: album.photos } : null;
        const photos = album.photos;
        if (photos === null) {
            _search(source, stream, callback);
            return;
        }
        const within = !source.limited ? photos : photos.filter(function(p) {
            return Period.matches(p.localDateTime, s.period, s.inSeason, new Date());
        });
        callback(null, _step(stream, within, { done: true }));
    });
}

// A small search in each shared album whose list did not come with it, a few at once at most, see
// NewPhotos.group. A failure changes nothing.
function _searchNew(source, done) {
    const s = source.settings;
    const albums = source.streams.map(function(stream) { return stream.shared; })
        .filter(function(album) { return album && album.photos === null; });
    if (albums.length === 0) {
        done();
        return;
    }
    const asked = s.news.group(albums);
    let waiting = asked.length;
    asked.forEach(function(album) {
        const filter = { albumIds: [album.id], createdAfter: s.news.since() };
        API.searchPage(s.server, s.key, filter, NEW_SIZE, null, function(err, page) {
            if (!err && s.news.age === source.newsAge) {
                s.news.learn(album.id, album.name, page.photos);
            }
            if (--waiting === 0) {
                done();
            }
        });
    });
}

// Looks for what is new, also of a list which is not asked anew yet, e.g. in the middle of a
// large album. done() after the answer, or once it takes too long.
function lookForNew(source, done = function() {}) {
    const s = source.settings;
    if (!s.news || s.news.age !== source.newsAge) {
        done();
        return;
    }
    const turn = source.turn;
    let isOver = false;
    const goOn = function() {
        if (!isOver && turn === source.turn) {
            isOver = true;
            done();
        }
    };
    _searchNew(source, goOn);
    if (s.later && !isOver) {
        s.later(NEW_WAIT_MS, goOn);
    }
}

// Tells `news` what is new in the shared albums, before the first batch goes out. A list the
// album came with tells it for free.
function _learnNew(source, done) {
    const s = source.settings;
    const shared = source.streams.map(function(stream) { return stream.shared; }).filter(Boolean);
    if (source.askedNew || !s.news || s.news.age !== source.newsAge || shared.length === 0) {
        done();
        return;
    }
    source.askedNew = true;
    shared.filter(function(album) { return album.photos !== null; })
          .forEach(function(album) { s.news.learn(album.id, album.name, album.photos); });
    lookForNew(source, done);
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

// callback(error, photos). One album that is gone does not stop the others; GONE means that
// nothing of the choice is left. After an error the same batch can be asked for again.
function nextBatch(source, callback) {
    const open = source.streams.filter(function(s) { return !s.done; });
    const turn = ++source.turn;
    const steps = [];
    const lists = open.map(function() { return []; });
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
        const photos = source.settings.merge === Merge.TURNS
            ? Period.inTurns(lists, Infinity)
            : steps.reduce(function(all, step) { return all.concat(step.photos); }, []);
        const batch = _unique(photos);
        _learnNew(source, function() {
            callback(null, source.settings.shuffle ? shuffled(batch) : batch);
        });
    }

    open.forEach(function(stream, at) {
        _readStream(source, stream, function(err, step) {
            if (turn !== source.turn) {
                return;
            }
            if (err && err.kind === Errors.ErrorKind.GONE && row(source.settings.kind).canBeGone) {
                gone = err;
                goneStreams.push(stream);
            } else if (err && err.kind === Errors.ErrorKind.GONE) {
                error = { kind: Errors.ErrorKind.SERVER, detail: err.detail };
            } else if (err) {
                error = err;
            } else {
                // So the photo can say where it comes from.
                if (stream.album) {
                    step.photos.forEach(function(p) { p.album = stream.album; });
                }
                steps.push(step);
                lists[at] = step.photos;
            }

            waiting--;
            if (waiting === 0) {
                finish();
            }
        });
    });
}
