import QtQuick

import "Addresses.js" as Addresses
import "ErrorKinds.js" as Errors
import "ImmichApi.js" as API
import "PhotoStore.js" as Store

/**
 * What the settings pages ask of the server: connect, check, list albums and people, their small
 * pictures. The key goes only to the server and the wallet. Every callback is callback(error, result).
 *
 *   settings page ─► ServerLink ─┬► KeyStore
 *                                ├► PhotoStore (counts another key)
 *                                └► ImmichApi, guarded by a Deadline
 */
QtObject {
    id: link

    readonly property KeyStore _keys: KeyStore {}

    // Somebody waits in front of the "Connect" button, so this gives up sooner than the lists.
    readonly property Deadline _connecting: Deadline {
        limit: 20000
    }

    readonly property Deadline _listing: Deadline {}

    readonly property ErrorLog _log: ErrorLog {}

    // The tests put servers with https in its place.
    property var _ping: API.ping

    // Counts up with cancel(); the key of an earlier attempt is not kept.
    property int _attempt: 0

    // The server asked last.
    property string _server: ""

    // The key of the last list, so that its many pictures do not each ask the wallet.
    property string _key: ""
    property string _keyServer: ""

    // The address as it is used, for the page to show: "photos.example.org/" -> "https://photos.example.org"
    function cleanUrl(url) {
        return Addresses.cleanUrl(url);
    }

    // The server behind what was typed. Without a scheme https, then http, which counts only in
    // one's own network. callback(error, address), e.g. "http://nas:2283"
    function findServer(text, callback) {
        const urls = Addresses.serverUrls(text);
        const done = _log.watch(callback);
        _tryUrls(urls, null, function(err, server) {
            const isPlain = !err && server !== urls[0] && server.startsWith("http:");
            if (!isPlain || Addresses.isHomeAddress(server)) {
                done(err, server);
                return;
            }
            // Nothing has moved, and the address is the user's own: named as typed, unchecked.
            done({ kind: Errors.ErrorKind.PLAIN_ONLY, detail: Errors.LogDetail.NO_HTTPS,
                   address: "http://" + text.trim() }, null);
        });
    }

    // Whether the key travels readable to this address, within one's own network.
    function isPlainAtHome(url) {
        return url.startsWith("http://") && Addresses.isHomeAddress(url);
    }

    // refused: the error of an Immich which answered, told rather than a later "no answer". One
    // with an address beats one without, else the first counts: https is tried first. An address
    // ends the search, unless it only names the same one over http, which is tried next: at home
    // that connects.
    function _tryUrls(urls, refused, callback) {
        _ping(urls[0], _connecting.guard(function(err, server) {
            const address = err && err.address || "";
            const isAnswered = err !== null && err.kind !== Errors.ErrorKind.UNREACHABLE;
            const told = isAnswered && (!refused || !refused.address && address !== "") ? err : refused;
            const overHttp = urls[0].replace(/^https:/, "http:");
            if (err && urls.length > 1 && (address === "" || address === overHttp)) {
                _tryUrls(urls.slice(1), told, callback);
                return;
            }
            callback(err ? told || err : null, err ? null : server);
        }));
    }

    // The same failure at another server is news again.
    function _turnTo(server) {
        if (server === _server) {
            return;
        }
        _server = server;
        _log.forget();
    }

    // Checks the key and keeps it in the wallet. `server` is a cleaned address.
    // callback(error, lacking, used): the optional rights the key does not have, and the address
    // the key is stored for, e.g. https where `server` redirects there
    function connectTo(server, key, callback) {
        _turnTo(server);
        const done = _log.watch(callback);
        const attempt = _attempt;
        const isWanted = function() { return attempt === link._attempt; };
        // First without the key: a redirect would take it along, and only Immich may get it.
        _ping(server, _connecting.guard(function(pingError, used) {
            if (pingError) {
                done(pingError, null);
                return;
            }
            _checkAndSave(used, key, function(err, lacking) { done(err, lacking, used); }, isWanted);
        }));
    }

    // Takes back the attempt to connect that is on its way: its key is not stored.
    function cancel() {
        _attempt++;
    }

    function _checkAndSave(server, key, done, isWanted) {
        if (!isWanted()) {
            return;
        }
        API.checkKey(server, key, _connecting.guard(function(err, lacking) {
            if (err) {
                done(err, null);
                return;
            }
            _keys.save(server, key, function(ok, change) {
                // It may be another account: widgets drop what they kept when they read it.
                if (ok && change === KeyStore.Change.OTHER) {
                    Store.countNewKey(server);
                }
                done(ok ? null : { kind: Errors.ErrorKind.NOT_STORED }, ok ? lacking : null);
            }, isWanted);
        }));
    }

    // Whether the wallet has a key for this address already, e.g. stored by the widget.
    // callback(has): false also where the wallet stays locked
    function hasKey(url, callback) {
        const server = cleanUrl(url);
        _keys.has(server, function(isThere) {
            if (!isThere) {
                callback(false);
                return;
            }
            _keys.load(server, function(ok, key) { callback(ok && key !== ""); });
        });
    }

    // Whether the server still takes the stored key. callback(error, lacking)
    function checkStored(url, callback) {
        _withKey(API.checkKey, url, _connecting, callback);
    }

    // callback(error, albums)
    function fetchAlbums(url, callback) {
        _withKey(API.fetchAlbums, url, _listing, callback);
    }

    // callback(error, people): all, also those without a name
    function fetchPeople(url, callback) {
        _withKey(API.fetchPeople, url, _listing, callback);
    }

    // callback(error, dataUri): the cover of an album, by the id of its photo
    function loadCover(url, assetId, callback) {
        _picture(API.loadCover, url, assetId, callback);
    }

    // callback(error, dataUri): the face of a person
    function loadFace(url, personId, callback) {
        _picture(API.loadFace, url, personId, callback);
    }

    // Only after a list of the same address. A missing picture is no news for the log.
    function _picture(load, url, id, callback) {
        const server = Addresses.cleanUrl(url);
        if (server !== _keyServer) {
            callback({ kind: Errors.ErrorKind.NOT_CONNECTED }, null);
            return;
        }
        load(server, _key, id, _listing.guard(callback));
    }

    // ask: API.checkKey, API.fetchAlbums or API.fetchPeople, with the key stored for this address
    function _withKey(ask, url, deadline, callback) {
        const server = Addresses.cleanUrl(url);
        _turnTo(server);
        const done = _log.watch(callback);
        _keys.load(server, function(ok, key) {
            if (!ok) {
                done({ kind: Errors.ErrorKind.LOCKED }, null);
                return;
            }
            if (key === "") {
                done({ kind: Errors.ErrorKind.NOT_CONNECTED }, null);
                return;
            }
            _key = key;
            _keyServer = server;
            ask(server, key, deadline.guard(done));
        });
    }
}
