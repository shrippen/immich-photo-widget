.pragma library
.import "Database.js" as Database

// Keeps the last shown photos, for while the server is away. Never the API key.
//
//   photo_user  which source each widget shows, e.g. ("12", "https://nas recent")
//   kept_photo  the pictures of these sources
//   key_mark    how often a new key has emptied a server: a number, nothing of the key
//
// One rule for several widgets: a source no widget shows any more is emptied, e.g. after another
// server address; what another widget still shows stays. A widget only forgets in its own source,
// except for a photo the server no longer has.

const MAX_PHOTOS = 60;
// Characters of the data URIs, one byte each in the database.
const MAX_BYTES = 40 * 1024 * 1024;
const MAX_PHOTO_BYTES = 8 * 1024 * 1024;
const MAX_AGE_MS = 90 * 24 * 60 * 60 * 1000;

// What a new photo does where the store is full. A source with nothing kept always gets one.
var WhenFull = {
    REPLACE: "replace",
    SKIP: "skip"
};

// What became of a new photo.
var Outcome = {
    NOT_KEPT: "notKept",
    ADDED: "added",
    REPLACED: "replaced",
    FULL: "full",
    // A new key was entered since this widget read its own.
    OUTDATED: "outdated"
};

const CREATE = [
    "CREATE TABLE IF NOT EXISTS photo_user (widget TEXT PRIMARY KEY, source TEXT NOT NULL, "
    + "used INTEGER NOT NULL)",
    "CREATE TABLE IF NOT EXISTS kept_photo (source TEXT NOT NULL, photo TEXT NOT NULL, "
    + "server TEXT NOT NULL, uri TEXT NOT NULL, size INTEGER NOT NULL, info TEXT, favorite INTEGER, "
    + "shown INTEGER NOT NULL, PRIMARY KEY (source, photo))",
    "CREATE TABLE IF NOT EXISTS key_mark (server TEXT PRIMARY KEY, mark INTEGER NOT NULL)"
];

// A damaged database keeps nothing.
function _run(work) {
    Database.run(function(tx) {
        CREATE.forEach(function(sql) { tx.executeSql(sql); });
        work(tx);
    });
}

function _list(rows) {
    const list = [];
    for (let i = 0; i < rows.length; i++) {
        list.push(rows.item(i));
    }
    return list;
}

// Drops what is too old and what no widget shows.
function _sweep(tx, now) {
    tx.executeSql("DELETE FROM photo_user WHERE used < ?", [now - MAX_AGE_MS]);
    tx.executeSql("DELETE FROM kept_photo WHERE shown < ?", [now - MAX_AGE_MS]);
    tx.executeSql("DELETE FROM kept_photo WHERE source NOT IN (SELECT source FROM photo_user)");
}

function _use(tx, widget, source, now) {
    tx.executeSql("INSERT OR REPLACE INTO photo_user VALUES (?, ?, ?)", [widget, source, now]);
}

// The least recently shown leave first. The newest of each source leaves last: a photo of the day
// must not give way to the slideshow of another widget.
function _trim(tx) {
    const all = _list(tx.executeSql("SELECT source, photo, size FROM kept_photo ORDER BY shown DESC, rowid DESC").rows);
    const seen = new Set();
    const newest = [];
    const older = [];
    all.forEach(function(p) {
        (seen.has(p.source) ? older : newest).push(p);
        seen.add(p.source);
    });

    let count = 0;
    let bytes = 0;
    newest.concat(older).forEach(function(p) {
        if (count < MAX_PHOTOS && bytes + p.size <= MAX_BYTES) {
            count++;
            bytes += p.size;
            return;
        }
        tx.executeSql("DELETE FROM kept_photo WHERE source = ? AND photo = ?", [p.source, p.photo]);
    });
}

// Whether a new photo of this size would push another one out, and the source has one already.
function _isFull(tx, source, size) {
    const all = tx.executeSql("SELECT COUNT(*) AS count, TOTAL(size) AS bytes, "
                              + "TOTAL(source = ?) AS own FROM kept_photo", [source]).rows.item(0);
    const isFull = all.count >= MAX_PHOTOS || all.bytes + size > MAX_BYTES;
    return { isFull: isFull, hasOwn: all.own > 0 };
}

function _markOf(tx, server) {
    const rows = tx.executeSql("SELECT mark FROM key_mark WHERE server = ?", [server]).rows;
    return rows.length > 0 ? Number(rows.item(0).mark) : 0;
}

function mark(server) {
    let found = 0;
    _run(function(tx) { found = _markOf(tx, server); });
    return found;
}

// What a photo on screen needs to know, from the indexes alone, without reading any picture:
// { mark, isKept, hasOwn: the source has something kept }. Another widget may have taken it.
function look(server, source, photo) {
    const found = { mark: 0, isKept: false, hasOwn: false };
    _run(function(tx) {
        const row = tx.executeSql("SELECT EXISTS(SELECT 1 FROM kept_photo WHERE source = ? AND photo = ?) "
                                  + "AS kept, EXISTS(SELECT 1 FROM kept_photo WHERE source = ?) AS own",
                                  [source, photo, source]).rows.item(0);
        found.mark = _markOf(tx, server);
        found.isKept = Number(row.kept) === 1;
        found.hasOwn = Number(row.own) === 1;
    });
    return found;
}

// The ids kept of a source.
function ids(source) {
    let found = [];
    _run(function(tx) {
        const rows = tx.executeSql("SELECT photo FROM kept_photo WHERE source = ?", [source]).rows;
        found = _list(rows).map(function(row) { return row.photo; });
    });
    return found;
}

// The widget shows this source from now on.
function claim(widget, source, now) {
    _run(function(tx) {
        _use(tx, widget, source, now);
        _sweep(tx, now);
    });
}

// The widget shows nothing any more, e.g. after its address was cleared.
function release(widget, now) {
    _run(function(tx) {
        tx.executeSql("DELETE FROM photo_user WHERE widget = ?", [widget]);
        _sweep(tx, now);
    });
}

// A new photo, or one another widget of the source has kept: what is null stays as it was.
// photo: { widget, source, server, id, uri, info (or null), favorite (or null), mark (if known) }
// Returns an Outcome.
function keep(photo, now, whenFull) {
    let outcome = Outcome.NOT_KEPT;
    const before = " FROM kept_photo WHERE source = ? AND photo = ?)";
    if (photo.uri.length > MAX_PHOTO_BYTES) {
        return outcome;
    }
    const info = photo.info === null ? null : JSON.stringify(photo.info);
    const favorite = photo.favorite === null ? null : Number(photo.favorite);

    _run(function(tx) {
        if (photo.mark !== undefined && photo.mark !== _markOf(tx, photo.server)) {
            outcome = Outcome.OUTDATED;
            return;
        }
        const room = _isFull(tx, photo.source, photo.uri.length);
        if (room.isFull && room.hasOwn && whenFull === WhenFull.SKIP) {
            outcome = Outcome.FULL;
            return;
        }
        _use(tx, photo.widget, photo.source, now);
        tx.executeSql("INSERT OR REPLACE INTO kept_photo VALUES (?, ?, ?, ?, ?, "
                      + "COALESCE(?, (SELECT info" + before + "), "
                      + "COALESCE(?, (SELECT favorite" + before + "), ?)",
                      [photo.source, photo.id, photo.server, photo.uri, photo.uri.length,
                       info, photo.source, photo.id, favorite, photo.source, photo.id, now]);
        _trim(tx);
        outcome = room.isFull ? Outcome.REPLACED : Outcome.ADDED;
    });
    return outcome;
}

// A kept photo was shown again.
function touch(widget, source, photo, now) {
    _run(function(tx) {
        tx.executeSql("UPDATE kept_photo SET shown = ? WHERE source = ? AND photo = ?", [now, source, photo]);
        _use(tx, widget, source, now);
    });
}

// What is known by now about a photo; null: as before.
function tell(server, photo, info, favorite) {
    _run(function(tx) {
        tx.executeSql("UPDATE kept_photo SET info = COALESCE(?, info), favorite = COALESCE(?, favorite) "
                      + "WHERE server = ? AND photo = ?",
                      [info === null ? null : JSON.stringify(info),
                       favorite === null ? null : Number(favorite), server, photo]);
    });
}

// The kept photos of a source without their pictures, the last shown first:
// [{ id, info (or null), isFavorite (or null), shown }]
function photos(source) {
    let found = [];
    _run(function(tx) {
        const rows = tx.executeSql("SELECT photo, info, favorite, shown FROM kept_photo WHERE source = ? "
                                   + "AND shown >= ? ORDER BY shown DESC, rowid DESC",
                                   [source, Date.now() - MAX_AGE_MS]).rows;
        found = _list(rows).map(function(row) {
            // LocalStorage gives NULL as "" or null.
            return {
                id: row.photo,
                info: row.info ? JSON.parse(row.info) : null,
                isFavorite: row.favorite === null || row.favorite === "" ? null : Number(row.favorite) === 1,
                shown: Number(row.shown)
            };
        });
    });
    return found;
}

// The data URI of a kept photo, or "".
function picture(source, photo) {
    let uri = "";
    _run(function(tx) {
        const rows = tx.executeSql("SELECT uri FROM kept_photo WHERE source = ? AND photo = ? AND shown >= ?",
                                   [source, photo, Date.now() - MAX_AGE_MS]).rows;
        uri = rows.length > 0 ? rows.item(0).uri : "";
    });
    return uri;
}

// E.g. photos hidden in this widget.
function forget(source, photoIds) {
    _run(function(tx) {
        photoIds.forEach(function(id) {
            tx.executeSql("DELETE FROM kept_photo WHERE source = ? AND photo = ?", [source, id]);
        });
    });
}

// The server no longer shows it: gone for every widget.
function forgetGone(server, photo) {
    _run(function(tx) {
        tx.executeSql("DELETE FROM kept_photo WHERE server = ? AND photo = ?", [server, photo]);
    });
}

// E.g. a new key: it may be another account.
function forgetServer(server) {
    _run(function(tx) {
        tx.executeSql("DELETE FROM kept_photo WHERE server = ?", [server]);
        tx.executeSql("INSERT OR REPLACE INTO key_mark VALUES (?, ?)", [server, _markOf(tx, server) + 1]);
    });
}

// The server says there is nothing in this source.
function forgetSource(source) {
    _run(function(tx) {
        tx.executeSql("DELETE FROM kept_photo WHERE source = ?", [source]);
    });
}
