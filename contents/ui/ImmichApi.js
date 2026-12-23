.pragma library

// Requests to an Immich server, v2 to v4. Every callback is callback(error, result); an error
// is { kind: ErrorKind, detail: "HTTP 500" }.

var ErrorKind = {
    NONE: "",
    UNREACHABLE: "unreachable",
    KEY: "key",
    PERMISSION: "permission",
    GONE: "gone",
    SERVER: "server",
    NOT_CONNECTED: "notConnected",
    NO_ALBUM: "noAlbum",
    NO_PERSON: "noPerson",
    EMPTY: "empty",
    LOCKED: "locked",
    NOT_STORED: "notStored"
};

const HTTP_NONE = 0;
const HTTP_OK_FIRST = 200;
const HTTP_OK_LAST = 299;
const HTTP_BAD_REQUEST = 400;
const HTTP_UNAUTHORIZED = 401;
const HTTP_FORBIDDEN = 403;
const HTTP_NOT_FOUND = 404;
const PONG = "pong";

// What every source shows: photos, no videos, nothing archived. Without `visibility` Immich v3
// and later also return the archive.
const PHOTO_FILTER = { type: "IMAGE", visibility: "timeline" };

// ---------------------------------------------------------------------------
// Requests
// ---------------------------------------------------------------------------

// " photos.example.org/" -> "https://photos.example.org"; without a scheme Qt looks for a file.
function cleanUrl(url) {
    const text = url.trim().replace(/\/+$/, "");
    return text === "" || text.includes("://") ? text : "https://" + text;
}

// True when every other request would fail the same way.
function stopsAll(kind) {
    return [ErrorKind.UNREACHABLE, ErrorKind.KEY, ErrorKind.PERMISSION].includes(kind);
}

function _httpError(status) {
    const detail = "HTTP " + status;
    switch (status) {
    case HTTP_NONE:
        return { kind: ErrorKind.UNREACHABLE, detail: detail };
    case HTTP_UNAUTHORIZED:
        return { kind: ErrorKind.KEY, detail: detail };
    case HTTP_FORBIDDEN:
        return { kind: ErrorKind.PERMISSION, detail: detail };
    case HTTP_BAD_REQUEST: // Immich answers so for an album that is gone or no longer shared
    case HTTP_NOT_FOUND:
        return { kind: ErrorKind.GONE, detail: detail };
    default:
        return { kind: ErrorKind.SERVER, detail: detail };
    }
}

// Sends a request. "Gone" is only told when it is sure: a proxy says the same about everything
// while Immich starts.
//
//   request ─► 404 ─► ping ─┬► no answer: SERVER
//                           └► pong: request again ─► 404: GONE
function _send(request, read, callback) {
    _sendOnce(request, read, function(err, result) {
        if (!err || err.kind !== ErrorKind.GONE) {
            callback(err, result);
            return;
        }
        _ping(request.server, function(isUp) {
            if (!isUp) {
                callback({ kind: ErrorKind.SERVER, detail: err.detail }, null);
                return;
            }
            _sendOnce(request, read, callback);
        });
    });
}

// callback(isUp): whether Immich itself answers; it needs no key for that.
function _ping(server, callback) {
    const request = { server: server, key: "", path: "server/ping", accept: "application/json" };
    _sendOnce(request, function(xhr) { return JSON.parse(xhr.responseText).res; }, function(err, answer) {
        callback(!err && answer === PONG);
    });
}

// read(xhr) turns the answer into the result.
function _sendOnce(request, read, callback) {
    const xhr = new XMLHttpRequest();
    xhr.open(request.body ? "POST" : "GET", request.server + "/api/" + request.path, true);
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
        if (xhr.status < HTTP_OK_FIRST || xhr.status > HTTP_OK_LAST) {
            callback(_httpError(xhr.status), null);
            return;
        }

        let result = null;
        try {
            result = read(xhr);
        } catch (e) {
            // E.g. the login page of a proxy instead of JSON.
            callback({ kind: ErrorKind.SERVER, detail: e.message }, null);
            return;
        }
        callback(null, result);
    };
    xhr.send(request.body ? JSON.stringify(request.body) : undefined);
}

function _json(server, key, path, body, callback) {
    const request = { server: server, key: key, path: path, body: body, accept: "application/json" };
    _send(request, function(xhr) { return JSON.parse(xhr.responseText); }, callback);
}

// Asks for the key's own record: the server's ping would answer without a key, too.
function checkKey(server, key, callback) {
    _json(server, key, "api-keys/me", null, function(err, record) {
        const isImmich = !err && record && record.id;
        callback(err || isImmich ? err : { kind: ErrorKind.SERVER, detail: "no key record" }, record);
    });
}

// ---------------------------------------------------------------------------
// Photo lists
// ---------------------------------------------------------------------------

function _photoQuery(filter, size) {
    return Object.assign({ size: size }, PHOTO_FILTER, filter);
}

// Whether a photo is still shown: error GONE when it was deleted or archived.
function checkPhoto(server, key, assetId, callback) {
    _json(server, key, "assets/" + assetId, null, function(err, asset) {
        if (!err && (asset.isTrashed || !_isShown(asset))) {
            err = { kind: ErrorKind.GONE, detail: asset.visibility };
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
        callback(null, { photos: found.items, next: following });
    });
}

function searchRandom(server, key, filter, size, callback) {
    _json(server, key, "search/random", _photoQuery(filter, size), callback);
}

// The photos of an album as the server lists them, or null from v3 on, where the search has them.
// Up to v2 the search leaves out other people's photos in a shared album.
function albumPhotos(server, key, albumId, callback) {
    _json(server, key, "albums/" + albumId, null, function(err, album) {
        if (err) {
            callback(err, null);
            return;
        }
        callback(null, Array.isArray(album.assets) ? album.assets.filter(_isShown) : null);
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

// The photo as a data URI: a QML Image sends no headers, and the key has no place in a URL,
// where logs keep it.
function loadPhoto(server, key, assetId, callback) {
    const request = {
        server: server,
        key: key,
        path: "assets/" + assetId + "/thumbnail?size=preview",
        accept: "image/*",
        binary: true
    };
    _send(request, function(xhr) {
        const mime = (xhr.getResponseHeader("Content-Type") || "image/jpeg").split(";")[0].trim();
        return "data:" + mime + ";base64," + _toBase64(xhr.response);
    }, callback);
}

// ---------------------------------------------------------------------------
// Pickers in the settings
// ---------------------------------------------------------------------------

function fetchAlbums(server, key, callback) {
    _json(server, key, "albums", null, callback);
}

// All named people; the server sends them in pages.
function fetchPeople(server, key, callback) {
    const people = [];

    function load(page) {
        _json(server, key, "people?page=" + page, null, function(err, data) {
            if (err) {
                callback(err, null);
                return;
            }

            people.push(...data.people.filter(function(p) { return (p.name || "").trim() !== ""; }));
            if (data.hasNextPage) {
                load(page + 1);
                return;
            }
            callback(null, people);
        });
    }

    load(1);
}
