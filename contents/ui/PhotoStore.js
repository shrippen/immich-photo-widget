.pragma library
.import "Database.js" as Database

// Keeps the last shown photos of each widget, for while the server is away. Never the API key.
//
//   widget_photo  each row is one widget's, e.g. ("12", "1a2b", "https://nas recent", …)
//   key_mark      how often a server got another key: a number, nothing of the key
//   key_emptied   widgets a new key left without photos, until they keep one again
//
// A widget reads, drops and counts its own rows only. The one exception: what was not shown for
// 90 days leaves, whoever's it is, e.g. of a removed widget.

const MAX_PHOTOS = 60;
// Characters of the data URIs, one byte each in the database.
const MAX_BYTES = 40 * 1024 * 1024;
const MAX_PHOTO_BYTES = 8 * 1024 * 1024;
const MAX_AGE_MS = 90 * 24 * 60 * 60 * 1000;

// What a new photo does where the widget's store is full.
var WhenFull = {
    REPLACE: "replace",
    SKIP: "skip"
};

// What became of a new photo.
var Outcome = {
    NOT_KEPT: "notKept",
    ADDED: "added",
    REPLACED: "replaced",
    FULL: "full"
};

const CREATE = [
    "CREATE TABLE IF NOT EXISTS widget_photo (widget TEXT NOT NULL, photo TEXT NOT NULL, "
    + "source TEXT NOT NULL, server TEXT NOT NULL, mark INTEGER NOT NULL, uri TEXT NOT NULL, "
    + "size INTEGER NOT NULL, info TEXT, favorite INTEGER, shown INTEGER NOT NULL, "
    + "thumbhash TEXT, PRIMARY KEY (widget, photo))",
    "CREATE TABLE IF NOT EXISTS key_mark (server TEXT PRIMARY KEY, mark INTEGER NOT NULL)",
    "CREATE TABLE IF NOT EXISTS key_emptied (widget TEXT PRIMARY KEY, source TEXT NOT NULL)"
];

// A table from before `thumbhash` gets the column: its rows do not tell their picture.
function _migrate(tx) {
    const columns = _list(tx.executeSql("PRAGMA table_info(widget_photo)").rows);
    if (!columns.some(function(c) { return c.name === "thumbhash"; })) {
        tx.executeSql("ALTER TABLE widget_photo ADD COLUMN thumbhash TEXT");
    }
}

// A damaged database keeps nothing.
function _run(work) {
    Database.run(function(tx) {
        CREATE.forEach(function(sql) { tx.executeSql(sql); });
        _migrate(tx);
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

function _markOf(tx, server) {
    const rows = tx.executeSql("SELECT mark FROM key_mark WHERE server = ?", [server]).rows;
    return rows.length > 0 ? Number(rows.item(0).mark) : 0;
}

// Another key was saved for this server.
function countNewKey(server) {
    _run(function(tx) {
        tx.executeSql("INSERT OR REPLACE INTO key_mark VALUES (?, ?)", [server, _markOf(tx, server) + 1]);
    });
}

// The widget has read its key: what it kept under an earlier one goes, it may be another
// account's. Returns the mark to keep new photos with.
function keyRead(widget, server) {
    let mark = 0;
    _run(function(tx) {
        mark = _markOf(tx, server);
        const stale = tx.executeSql("SELECT source FROM widget_photo WHERE widget = ? AND server = ? "
                                    + "AND mark != ? LIMIT 1", [widget, server, mark]).rows;
        if (stale.length === 0) {
            return;
        }
        const source = stale.item(0).source;
        tx.executeSql("DELETE FROM widget_photo WHERE widget = ? AND server = ? AND mark != ?",
                      [widget, server, mark]);
        tx.executeSql("INSERT OR REPLACE INTO key_emptied SELECT ?, ? "
                      + "WHERE NOT EXISTS (SELECT 1 FROM widget_photo WHERE widget = ?)",
                      [widget, source, widget]);
    });
    return mark;
}

// Whether a new key took the widget's photos and none has been kept since.
function lostToNewKey(widget) {
    let isLost = false;
    _run(function(tx) {
        isLost = tx.executeSql("SELECT 1 FROM key_emptied WHERE widget = ?", [widget]).rows.length > 0;
    });
    return isLost;
}

// The widget shows this source from now on.
function claim(widget, source, now) {
    _run(function(tx) {
        tx.executeSql("DELETE FROM widget_photo WHERE widget = ? AND source != ?", [widget, source]);
        tx.executeSql("DELETE FROM key_emptied WHERE widget = ? AND source != ?", [widget, source]);
        tx.executeSql("DELETE FROM widget_photo WHERE shown < ?", [now - MAX_AGE_MS]);
    });
}

// Drops all the widget kept, e.g. after its address was cleared.
function release(widget) {
    _run(function(tx) {
        tx.executeSql("DELETE FROM widget_photo WHERE widget = ?", [widget]);
        tx.executeSql("DELETE FROM key_emptied WHERE widget = ?", [widget]);
    });
}

// The least recently shown leave first. Returns their ids.
function _trim(tx, widget) {
    const all = _list(tx.executeSql("SELECT photo, size FROM widget_photo WHERE widget = ? "
                                    + "ORDER BY shown DESC, rowid DESC", [widget]).rows);
    let count = 0;
    let bytes = 0;
    const dropped = [];
    all.forEach(function(p) {
        if (count < MAX_PHOTOS && bytes + p.size <= MAX_BYTES) {
            count++;
            bytes += p.size;
            return;
        }
        tx.executeSql("DELETE FROM widget_photo WHERE widget = ? AND photo = ?", [widget, p.photo]);
        dropped.push(p.photo);
    });
    return dropped;
}

// Whether a new photo of this size would push another one out.
function _isFull(tx, widget, size) {
    const all = tx.executeSql("SELECT COUNT(*) AS count, TOTAL(size) AS bytes FROM widget_photo "
                              + "WHERE widget = ?", [widget]).rows.item(0);
    return all.count >= MAX_PHOTOS || all.bytes + size > MAX_BYTES;
}

// A new photo. photo: { widget, source, server, id, uri, info (or null), favorite (or null),
// thumbhash (of the picture, if known), mark (if a key was read) }. Returns { outcome, dropped: ids pushed out }.
function keep(photo, now, whenFull) {
    const kept = { outcome: Outcome.NOT_KEPT, dropped: [] };
    if (photo.uri.length > MAX_PHOTO_BYTES) {
        return kept;
    }
    const info = photo.info === null ? null : JSON.stringify(photo.info);
    const favorite = photo.favorite === null ? null : Number(photo.favorite);

    _run(function(tx) {
        const isFull = _isFull(tx, photo.widget, photo.uri.length);
        if (isFull && whenFull === WhenFull.SKIP) {
            kept.outcome = Outcome.FULL;
            return;
        }
        const mark = photo.mark !== undefined ? photo.mark : _markOf(tx, photo.server);
        tx.executeSql("INSERT OR REPLACE INTO widget_photo VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                      [photo.widget, photo.id, photo.source, photo.server, mark, photo.uri,
                       photo.uri.length, info, favorite, now, photo.thumbhash || ""]);
        tx.executeSql("DELETE FROM key_emptied WHERE widget = ?", [photo.widget]);
        kept.dropped = _trim(tx, photo.widget);
        kept.outcome = isFull ? Outcome.REPLACED : Outcome.ADDED;
    });
    return kept;
}

// A kept photo was shown again.
function touch(widget, photo, now) {
    _run(function(tx) {
        tx.executeSql("UPDATE widget_photo SET shown = ? WHERE widget = ? AND photo = ?", [now, widget, photo]);
    });
}

// What is known by now about a photo; null: as before.
function tell(widget, photo, info, favorite) {
    _run(function(tx) {
        tx.executeSql("UPDATE widget_photo SET info = COALESCE(?, info), favorite = COALESCE(?, favorite) "
                      + "WHERE widget = ? AND photo = ?",
                      [info === null ? null : JSON.stringify(info),
                       favorite === null ? null : Number(favorite), widget, photo]);
    });
}

// The kept photos of a widget without their pictures, the last shown first:
// [{ id, info (or null), isFavorite (or null), shown, thumbhash (or "") }]
function photos(widget) {
    let found = [];
    _run(function(tx) {
        const rows = tx.executeSql("SELECT photo, info, favorite, shown, thumbhash FROM widget_photo WHERE widget = ? "
                                   + "AND shown >= ? ORDER BY shown DESC, rowid DESC",
                                   [widget, Date.now() - MAX_AGE_MS]).rows;
        found = _list(rows).map(function(row) {
            // LocalStorage gives NULL as "" or null.
            return {
                id: row.photo,
                info: row.info ? JSON.parse(row.info) : null,
                isFavorite: row.favorite === null || row.favorite === "" ? null : Number(row.favorite) === 1,
                shown: Number(row.shown),
                thumbhash: row.thumbhash || ""
            };
        });
    });
    return found;
}

// The data URI of a kept photo, or "".
function picture(widget, photo) {
    let uri = "";
    _run(function(tx) {
        const rows = tx.executeSql("SELECT uri FROM widget_photo WHERE widget = ? AND photo = ? AND shown >= ?",
                                   [widget, photo, Date.now() - MAX_AGE_MS]).rows;
        uri = rows.length > 0 ? rows.item(0).uri : "";
    });
    return uri;
}

// E.g. photos hidden here, or gone at the server.
function forget(widget, photoIds) {
    _run(function(tx) {
        photoIds.forEach(function(id) {
            tx.executeSql("DELETE FROM widget_photo WHERE widget = ? AND photo = ?", [widget, id]);
        });
    });
}
