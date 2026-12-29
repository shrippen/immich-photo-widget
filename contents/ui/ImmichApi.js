.pragma library
.import "Addresses.js" as Addresses
.import "ErrorKinds.js" as Errors
.import "PictureFormat.js" as Pictures
.import "Permissions.js" as Permissions

// Requests to an Immich server, v2 to v4. Every callback is callback(error, result); an error
// is { kind: ErrorKind, detail: "HTTP 500" }. The detail goes to the system log: only fixed words
// and status numbers, nothing the server or the user wrote.

const HTTP_NONE = 0;
const HTTP_OK_FIRST = 200;
const HTTP_OK_LAST = 299;
const HTTP_BAD_REQUEST = 400;
const HTTP_UNAUTHORIZED = 401;
const HTTP_FORBIDDEN = 403;
const HTTP_NOT_FOUND = 404;
const HTTP_SERVER_ERROR = 500;
const PONG = "pong";

// An older server answers so to a method it does not have.
const HTTP_METHOD_UNKNOWN = [404, 405];

// Whether to ask for the faces where the record has none, i.e. from v3 on.
var Faces = {
    ASK: "ask",
    SKIP: "skip"
};

var Favorite = {
    YES: "yes",
    NO: "no"
};

// What every source shows: photos, no videos, nothing archived. Without `visibility` Immich v3
// and later also return the archive.
const PHOTO_FILTER = { type: "IMAGE", visibility: "timeline" };

// ---------------------------------------------------------------------------
// Requests
// ---------------------------------------------------------------------------

// callback(isPong, answered): whether Immich answers, and the last URL of the redirects
function _askPing(server, callback) {
    let answered = "";
    const request = { server: server, key: "", path: Addresses.PING_PATH, accept: "application/json",
                      ended: function(url) { answered = url; } };
    const read = function(xhr) { return JSON.parse(xhr.responseText).res; };
    _sendOnce(request, read, function(err, word) { callback(!err && word === PONG, answered); });
}

// For connecting. callback(error, server): whether Immich answers at this address, and the
// address to use for it. It needs no key for that.
function ping(server, callback) {
    _askPing(server, function(isPong, answered) {
        const result = Addresses.pingResult(server, answered, isPong);
        callback(result.error || null, result.server || null);
    });
}

function _httpError(status) {
    return Object.assign({ status: status }, _errorOf(status));
}

function _errorOf(status) {
    const detail = "HTTP " + status;
    switch (status) {
    case HTTP_NONE:
        return { kind: Errors.ErrorKind.UNREACHABLE, detail: detail };
    case HTTP_UNAUTHORIZED:
        return { kind: Errors.ErrorKind.KEY, detail: detail };
    case HTTP_FORBIDDEN:
        return { kind: Errors.ErrorKind.PERMISSION, detail: detail };
    case HTTP_BAD_REQUEST: // Immich answers so for an album that is gone or no longer shared
    case HTTP_NOT_FOUND:
        return { kind: Errors.ErrorKind.GONE, detail: detail };
    default:
        return { kind: Errors.ErrorKind.SERVER, detail: detail };
    }
}

// Sends a request. "Gone" is only told when it is sure: a proxy says the same about everything
// while Immich starts.
//
//   request ─► 404 ─► ping ─┬► no answer: SERVER
//                           └► pong: request again ─► 404: GONE
function _send(request, read, callback) {
    _sendOnce(request, read, function(err, result) {
        if (!err || err.kind !== Errors.ErrorKind.GONE) {
            callback(err, result);
            return;
        }
        _ping(request.server, function(isUp) {
            if (!isUp) {
                callback({ kind: Errors.ErrorKind.SERVER, detail: err.detail }, null);
                return;
            }
            _sendOnce(request, read, callback);
        });
    });
}

// callback(isUp): whether Immich itself answers. Where a redirect leads does not count here: the
// rules for that are for connecting, and a deleted album stays "gone".
function _ping(server, callback) {
    _askPing(server, callback);
}

// read(xhr) turns the answer into the result.
function _sendOnce(request, read, callback) {
    const xhr = new XMLHttpRequest();
    xhr.open(request.method || (request.body ? "POST" : "GET"), request.server + "/api/" + request.path, true);
    xhr.setRequestHeader("x-api-key", request.key);
    xhr.setRequestHeader("Accept", request.accept);
    if (request.body) {
        xhr.setRequestHeader("Content-Type", "application/json");
    }
    if (request.binary) {
        xhr.responseType = "arraybuffer";
    }

    xhr.onreadystatechange = function() {
        if (xhr.readyState !== XMLHttpRequest.DONE) {
            return;
        }
        if (request.ended) {
            request.ended(String(xhr.responseURL));
        }
        if (xhr.status < HTTP_OK_FIRST || xhr.status > HTTP_OK_LAST) {
            // A request may say more about its refusal.
            const refused = _httpError(xhr.status);
            callback(request.explain ? request.explain(xhr, refused) : refused, null);
            return;
        }

        let result = null;
        try {
            result = read(xhr);
        } catch (e) {
            // E.g. the login page of a proxy instead of JSON. A reader may say more.
            callback({ kind: Errors.ErrorKind.SERVER, detail: e.detail || "unreadable answer" }, null);
            return;
        }
        callback(null, result);
    };
    xhr.send(request.body ? JSON.stringify(request.body) : undefined);
}

function _json(server, key, path, body, callback) {
    _send(_jsonRequest(server, key, path, body), _parsed, callback);
}

function _jsonRequest(server, key, path, body) {
    return { server: server, key: key, path: path, body: body, accept: "application/json" };
}

function _parsed(xhr) {
    return JSON.parse(xhr.responseText);
}

// Asks for the key's own record: the server's ping would answer without a key, too.
// callback(error, lacking): the optional rights to tell of that the key lacks, see Permissions.js. A
// missing needed one is an error with the names in `missing`.
function checkKey(server, key, callback) {
    _json(server, key, "api-keys/me", null, function(err, record) {
        if (err) {
            callback(err, null);
            return;
        }
        if (!record || !record.id) {
            callback({ kind: Errors.ErrorKind.SERVER, detail: "no key record" }, null);
            return;
        }

        const needed = Permissions.missing(record.permissions, Permissions.NEEDED);
        if (needed.length > 0) {
            callback({ kind: Errors.ErrorKind.PERMISSION, detail: "missing permission", missing: needed }, null);
            return;
        }
        callback(null, Permissions.missing(record.permissions, Permissions.TOLD));
    });
}

// ---------------------------------------------------------------------------
// Photo lists
// ---------------------------------------------------------------------------

function _photoQuery(filter, size) {
    // withExif: before v2.5 only there do the searches tell the shape of a photo.
    return Object.assign({ size: size, withExif: true }, PHOTO_FILTER, filter);
}

// The values of exifInfo.orientation that turn a photo on its side.
const SIDEWAYS = ["5", "6", "7", "8", "-90", "90"];

// The shape of a photo as it is seen, e.g. { width: 3000, height: 4000 }, or null where Immich
// tells none. From v2.5 `width` and `height` are turned as seen already; before there are only
// the numbers of the file and how to turn them.
function _shapeOf(asset) {
    if (asset.width > 0 && asset.height > 0) {
        return { width: asset.width, height: asset.height };
    }
    const exif = asset.exifInfo || {};
    if (!(exif.exifImageWidth > 0 && exif.exifImageHeight > 0)) {
        return null;
    }
    const isTurned = SIDEWAYS.includes(String(exif.orientation));
    return { width: isTurned ? exif.exifImageHeight : exif.exifImageWidth,
             height: isTurned ? exif.exifImageWidth : exif.exifImageHeight };
}

// The photos of a list, each with its `shape` where known.
function _shaped(assets) {
    assets.forEach(function(asset) { asset.shape = _shapeOf(asset); });
    return assets;
}

// Whether a photo is still shown: error GONE when it was deleted, trashed, archived or locked.
// Immich says 400 for a photo that is gone and 403 when the key lacks the right to read it,
// which says nothing about the photo.
function checkPhoto(server, key, assetId, callback) {
    _json(server, key, "assets/" + assetId, null, function(err, asset) {
        if (!err && (asset.isTrashed || !_isShown(asset))) {
            err = { kind: Errors.ErrorKind.GONE, detail: "photo not shown" };
        }
        callback(err, null);
    });
}

function _isShown(asset) {
    return asset.type === PHOTO_FILTER.type && asset.visibility === PHOTO_FILTER.visibility;
}

// One page of a search, newest first. `next` is null or goes into the following call:
//   from v3.2: { cursor: "..." }     before: { page: 2 }
// callback(error, { photos, next })
function searchPage(server, key, filter, size, next, callback) {
    const query = Object.assign(_photoQuery(filter, size), next);
    _json(server, key, "search/metadata", query, function(err, data) {
        if (err) {
            callback(err, null);
            return;
        }

        const found = data.assets;
        let following = null;
        if (found.nextCursor) {
            following = { cursor: found.nextCursor };
        } else if (found.nextPage) {
            following = { page: Number(found.nextPage) };
        }
        callback(null, { photos: _shaped(found.items), next: following });
    });
}

function searchRandom(server, key, filter, size, callback) {
    _json(server, key, "search/random", _photoQuery(filter, size), function(err, photos) {
        callback(err, err ? null : _shaped(photos));
    });
}

// Immich's answer, with status 400, while searching by picture content is switched off
const SEARCH_OFF = "Smart search is not enabled";

function _explainSearch(xhr, err) {
    // So Immich answers while its machine learning does not; a proxy says 502 or 503.
    if (err.status === HTTP_SERVER_ERROR) {
        return { kind: Errors.ErrorKind.SEARCH_AWAY, detail: err.detail };
    }
    if (err.status !== HTTP_BAD_REQUEST || !String(xhr.responseText).includes(SEARCH_OFF)) {
        return err;
    }
    return { kind: Errors.ErrorKind.NO_SEARCH, detail: "smart search off" };
}

// The `size` photos which show filter.query best, e.g. { query: "snow", language: "en" }. Immich
// ranks every photo, so there is always a next page, which is not asked for.
// callback(error, { photos, next: null or { page } }); NO_SEARCH: the server cannot search so.
function searchSmart(server, key, filter, size, callback) {
    const request = _jsonRequest(server, key, "search/smart", _photoQuery(filter, size));
    request.explain = _explainSearch;
    _send(request, _parsed, function(err, data) {
        // Still 404 after the ping: the server has no such search.
        if (err && err.status === HTTP_NOT_FOUND && err.kind === Errors.ErrorKind.GONE) {
            callback({ kind: Errors.ErrorKind.NO_SEARCH, detail: err.detail }, null);
            return;
        }
        if (err) {
            callback(err, null);
            return;
        }
        const found = data.assets;
        callback(null, { photos: _shaped(found.items), next: found.nextPage ? { page: Number(found.nextPage) } : null });
    });
}

// Shared with people. Immich also calls an album shared which only has a public link.
function _isShared(album) {
    return album.shared === true
           && (album.albumUsers || []).some(function(u) { return u.role !== "owner"; });
}

// An album: { name, shared, photos }. The photos as the server lists them, or null from v3 on, where
// the search has them. Up to v2 the search leaves out other people's photos in a shared album.
function readAlbum(server, key, albumId, callback) {
    _json(server, key, "albums/" + albumId, null, function(err, album) {
        if (err) {
            callback(err, null);
            return;
        }
        callback(null, {
            name: album.albumName || "",
            shared: _isShared(album),
            photos: Array.isArray(album.assets) ? _shaped(album.assets.filter(_isShown)) : null
        });
    });
}

function _askMemories(server, key, when, callback) {
    const path = "memories?type=on_this_day&for=" + when;
    const request = { server: server, key: key, path: path, accept: "application/json" };
    _sendOnce(request, function(xhr) { return JSON.parse(xhr.responseText); }, callback);
}

// callback(error, photos): what Immich remembers for `day`, e.g. "2026-12-24", of all earlier
// years, the oldest first. Immich 3.0 wants a time on the day and
// says 400 without; before and after, the day alone does.
function memoryPhotos(server, key, day, callback) {
    const read = function(err, memories) {
        if (err) {
            callback(err, null);
            return;
        }
        const photos = [];
        memories.sort(function(a, b) { return a.data.year - b.data.year; }).forEach(function(memory) {
            memory.assets.filter(function(a) { return !a.isTrashed && _isShown(a); }).forEach(function(a) {
                photos.push(a);
            });
        });
        callback(null, _shaped(photos));
    };

    _askMemories(server, key, day, function(err, memories) {
        if (!err || err.status !== HTTP_BAD_REQUEST) {
            read(err, memories);
            return;
        }
        _askMemories(server, key, day + "T00:00:00.000Z", read);
    });
}

// ---------------------------------------------------------------------------
// One photo
// ---------------------------------------------------------------------------

const BASE64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

// Slower than Qt.btoa, for Qt versions whose btoa takes only text.
function encodeBase64(bytes) {
    let out = "";
    for (let i = 0; i < bytes.length; i += 3) {
        const chunk = (bytes[i] << 16) | ((bytes[i + 1] || 0) << 8) | (bytes[i + 2] || 0);
        out += BASE64[chunk >> 18] + BASE64[(chunk >> 12) & 63];
        out += i + 1 < bytes.length ? BASE64[(chunk >> 6) & 63] : "=";
        out += i + 2 < bytes.length ? BASE64[chunk & 63] : "=";
    }
    return out;
}

function _toBase64(buffer) {
    const text = String(Qt.btoa(buffer));
    const expected = Math.ceil(buffer.byteLength / 3) * 4;
    return text.length === expected ? text : encodeBase64(new Uint8Array(buffer));
}

// A picture of a photo, as cropped or turned in Immich; size e.g. "preview". Immich before v2.5
// cannot edit and passes over `edited`.
function _picturePath(assetId, size) {
    return "assets/" + assetId + "/thumbnail?edited=true&size=" + size;
}

// The photo as a data URI: a QML Image sends no headers, and the key has no place in a URL,
// where logs keep it.
function loadPhoto(server, key, assetId, callback) {
    const request = {
        server: server,
        key: key,
        path: _picturePath(assetId, "preview"),
        accept: "image/*",
        binary: true
    };
    _send(request, _picture, _readable(callback));
}

// { format, uri }; what is no whole picture is an error.
function _picture(xhr) {
    const format = Pictures.detect(new Uint8Array(xhr.response));
    if (format === Pictures.Format.NONE) {
        throw { detail: Errors.LogDetail.UNREADABLE_PICTURE };
    }
    return { format: format, uri: "data:image/" + format + ";base64," + _toBase64(xhr.response) };
}

// callback(error, dataUri), only with pictures Qt can show: see PictureFormat.js.
function _readable(callback) {
    return function(err, picture) {
        if (err) {
            callback(err, null);
            return;
        }
        Pictures.whenKnown(picture.format, function(isReadable) {
            if (isReadable) {
                callback(null, picture.uri);
                return;
            }
            callback({ kind: Errors.ErrorKind.SERVER, detail: Errors.LogDetail.NO_WEBP,
                       isUnsupported: true }, null);
        });
    };
}

// A small picture for the settings. Sent once: a missing one only leaves its tile without.
function _loadSmall(server, key, path, callback) {
    const request = { server: server, key: key, path: path, accept: "image/*", binary: true };
    _sendOnce(request, _picture, _readable(callback));
}

// callback(error, isFavorite)
function readFavorite(server, key, assetId, callback) {
    _json(server, key, "assets/" + assetId, null, function(err, asset) {
        callback(err, err ? null : asset.isFavorite === true);
    });
}

// What the widget tells about one photo: callback(error, { isFavorite, info, refusedFaces }),
// e.g. info { taken: "2019-06-15T14:00:00.000Z", place: "Hamburg", people: ["Lina"],
// faces: [[0.4, 0.1, 0.6, 0.3]], thumbhash: "1QcSHQ…" }, without `faces` when asking for them
// failed. refusedFaces: the key may not read faces.
function readPhoto(server, key, assetId, faces, callback) {
    _json(server, key, "assets/" + assetId, null, function(err, asset) {
        if (err) {
            callback(err, null);
            return;
        }
        _readFaces(server, key, asset, faces, function(boxes, isRefused) {
            const info = _infoOf(asset);
            if (boxes !== null) {
                info.faces = boxes;
            }
            // Kept with the photo, so kept ones pair too.
            const shape = _shapeOf(asset);
            if (shape !== null) {
                info.shape = shape;
            }
            callback(null, { isFavorite: asset.isFavorite === true, info: info, refusedFaces: isRefused });
        });
    });
}

// callback(boxes, isRefused), see Framing; boxes are null when they could not be asked for. Up to
// v2 the record has the faces; from v3 on they are asked for on their own, with the right
// face.read.
function _readFaces(server, key, asset, faces, callback) {
    if (Array.isArray(asset.unassignedFaces)) {
        const named = (asset.people || []).reduce(function(all, p) { return all.concat(p.faces || []); }, []);
        callback(_boxes(named.concat(asset.unassignedFaces)), false);
        return;
    }
    if (faces === Faces.SKIP) {
        callback(null, false);
        return;
    }

    const request = { server: server, key: key, path: "faces?id=" + asset.id, accept: "application/json" };
    _sendOnce(request, function(xhr) { return _boxes(JSON.parse(xhr.responseText)); }, function(err, boxes) {
        const isRefused = !!err && err.kind === Errors.ErrorKind.PERMISSION;
        callback(boxes, isRefused);
    });
}

// Immich's boxes are pixels of the picture it looked at, turned like the preview: in parts of it
// they fit every size, e.g. [0.4, 0.1, 0.6, 0.3]
function _boxes(faces) {
    const part = function(value, of) { return Math.round(Math.min(Math.max(value / of, 0), 1) * 1e4) / 1e4; };
    return faces.map(function(f) {
        return [part(f.boundingBoxX1, f.imageWidth), part(f.boundingBoxY1, f.imageHeight),
                part(f.boundingBoxX2, f.imageWidth), part(f.boundingBoxY2, f.imageHeight)];
    }).filter(function(box) { return box[2] > box[0] && box[3] > box[1]; });
}

// The server leaves out what the key may not see. localDateTime is the time at the place where
// the photo was taken, written as UTC. thumbhash is Immich's hash of the picture: it tells the
// picture these details are of, and changes when the photo is edited.
function _infoOf(asset) {
    const exif = asset.exifInfo || {};
    const named = (asset.people || []).filter(function(p) { return !p.isHidden; });
    return {
        thumbhash: asset.thumbhash || "",
        taken: asset.localDateTime || "",
        place: exif.city || exif.country || "",
        people: named.map(function(p) { return (p.name || "").trim(); }).filter(Boolean)
    };
}

// From v4 a photo is changed with PATCH, before with PUT. Not sent through _send: a deleted
// photo must not read as an old server.
function setFavorite(server, key, assetId, mark, callback) {
    const request = {
        server: server,
        key: key,
        path: "assets/" + assetId,
        body: { isFavorite: mark === Favorite.YES },
        method: "PATCH",
        accept: "application/json"
    };
    const read = function(xhr) { return JSON.parse(xhr.responseText); };
    const answer = function(err) { _explainRefusal(server, key, assetId, err, callback); };
    _sendOnce(request, read, function(err) {
        if (!err || !HTTP_METHOD_UNKNOWN.includes(err.status)) {
            answer(err);
            return;
        }
        _sendOnce(Object.assign({}, request, { method: "PUT" }), read, answer);
    });
}

// Immich says 400 for a photo of somebody else and for a deleted one. Only the first can
// still be read, e.g. in a shared album.
function _explainRefusal(server, key, assetId, err, callback) {
    if (!err || err.status !== HTTP_BAD_REQUEST) {
        callback(err, null);
        return;
    }
    readFavorite(server, key, assetId, function(unreadable) {
        const notOwn = { kind: Errors.ErrorKind.NOT_OWN, detail: err.detail };
        callback(unreadable ? err : notOwn, null);
    });
}

// ---------------------------------------------------------------------------
// Pickers in the settings
// ---------------------------------------------------------------------------

// Every album the user sees, each once. Up to v2 the plain list has only own albums, and the
// shared ones, also other people's, come with shared=true. As with the photos of an album, only
// v2 lists `assets`; an empty list does not tell, so it is asked then, too. Each gets `isTogether`:
// shared with people, see _isShared.
function fetchAlbums(server, key, callback) {
    const told = function(albums) {
        return albums.map(function(album) { return Object.assign({}, album, { isTogether: _isShared(album) }); });
    };
    _json(server, key, "albums", null, function(err, own) {
        if (err || (own.length > 0 && !Array.isArray(own[0].assets))) {
            callback(err, err ? null : told(own));
            return;
        }
        _json(server, key, "albums?shared=true", null, function(sharedErr, shared) {
            if (sharedErr) {
                callback(sharedErr, null);
                return;
            }
            const ids = new Set(own.map(function(album) { return album.id; }));
            callback(null, told(own.concat(shared.filter(function(album) { return !ids.has(album.id); }))));
        });
    });
}

// The smallest size is WebP unless the server is set otherwise; the preview is mostly JPEG.
function loadCover(server, key, assetId, callback) {
    _loadSmall(server, key, _picturePath(assetId, "thumbnail"), function(err, uri) {
        if (!err || !err.isUnsupported) {
            callback(err, uri);
            return;
        }
        _loadSmall(server, key, _picturePath(assetId, "preview"), callback);
    });
}

function loadFace(server, key, personId, callback) {
    _loadSmall(server, key, "people/" + personId + "/thumbnail", callback);
}

// All people, also those without a name; the server sends them in pages.
function fetchPeople(server, key, callback) {
    const people = [];

    function load(page) {
        _json(server, key, "people?page=" + page, null, function(err, data) {
            if (err) {
                callback(err, null);
                return;
            }

            people.push(...data.people);
            if (data.hasNextPage) {
                load(page + 1);
                return;
            }
            callback(null, people);
        });
    }

    load(1);
}
