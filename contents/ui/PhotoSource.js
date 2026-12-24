.pragma library
.import "Choice.js" as Choice
.import "ErrorKinds.js" as Errors
.import "ImmichApi.js" as API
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

// Whether the source is of an earlier day; only what Immich remembers has one.
function isOutdated(source) {
    return source.day !== "" && source.day !== dayOf(new Date());
}

// How many photos one request asks for
function _sizeOf(source, count) {
    if (source.reading === Reading.SMART) {
        return Math.min(count || BEST_MATCHES, BEST_MATCHES);
    }
    return count === null || source.reading === Reading.ALBUM ? BATCH_SIZE : count;
}

// settings: { server, key, kind, ids, count (null: all photos), shuffle, hidden (ids, optional) }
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
        day: source.reading === Reading.MEMORIES ? dayOf(new Date()) : "",
        // The ids of that day's memories, none where the newest photos stand in.
        remembered: [],
        // One page of `count` photos, or pages until the end.
        single: !wantsAll && !isRandom,
        // Counts the batches asked for; the answer to an earlier one is dropped.
        turn: 0,
        size: _sizeOf(source, settings.count),
        streams: source.filters(settings.ids).map(function(filter) {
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

function _search(source, stream, callback) {
    const s = source.settings;
    if (source.random) {
        API.searchRandom(s.server, s.key, stream.filter, source.size, function(err, photos) {
            callback(err, err ? null : _step(stream, photos, { tried: true, done: photos.length === 0 }));
        });
        return;
    }

    const read = function(err, page) {
        if (err) {
            callback(err, null);
            return;
        }
        callback(null, _step(stream, page.photos, {
            tried: true,
            next: page.next,
            done: source.single || page.next === null
        }));
    };
    if (row(s.kind).reading === Reading.SMART) {
        API.searchSmart(s.server, s.key, stream.filter, source.size, read);
        return;
    }
    API.searchPage(s.server, s.key, stream.filter, source.size, stream.next, read);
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
        if (photos.every(function(p) { return hidden.includes(p.id); })) {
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
            if (err && err.kind === Errors.ErrorKind.GONE && row(source.settings.kind).canBeGone) {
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
