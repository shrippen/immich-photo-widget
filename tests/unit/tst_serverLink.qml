import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API

TestCase {
    id: test
    name: "ServerLink"

    readonly property string server: "http://127.0.0.1:18283/v4"

    Component { id: links; ServerLink {} }
    Component { id: stores; KeyStore {} }

    function init() {
        DBus.SessionBus.reset();
        change("");
    }

    function cleanupTestCase() {
        change("");
    }

    function change(query) {
        const got = { done: false };
        API._json(server, "", "change?" + query, null, function() { got.done = true; });
        tryVerify(function() { return got.done; });
    }

    // Calls ask(callback) and waits for what comes back.
    function answerOf(ask) {
        const got = { count: 0, err: null, result: null };
        ask(function(err, result) {
            got.count++;
            got.err = err;
            got.result = result;
        });
        tryCompare(got, "count", 1);
        return got;
    }

    function connectTo(link, key) {
        return answerOf(function(done) { link.connectTo(server, key, done); });
    }

    function store(key) {
        const got = { ok: null };
        createTemporaryObject(stores, test).save(server, key, function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
    }

    function stored() {
        const got = { key: null };
        createTemporaryObject(stores, test).load(server, function(ok, key) { got.key = key; });
        tryVerify(function() { return got.key !== null; });
        return got.key;
    }

    function test_cleanUrl() {
        const link = createTemporaryObject(links, test);
        compare(link.cleanUrl(" photos.example.org/ "), "https://photos.example.org");
    }

    function test_limits() {
        const link = createTemporaryObject(links, test);
        compare(link._connecting.limit, 20000);
        compare(link._listing.limit, 60000);
    }

    function test_connect() {
        const got = connectTo(createTemporaryObject(links, test), "key");
        compare(got.err, null);
        compare(stored(), "key");
    }

    function test_connectFails_data() {
        return [
            { tag: "key", key: "nope", query: "", kind: Errors.ErrorKind.KEY },
            { tag: "server", key: "key", query: "fail=500", kind: Errors.ErrorKind.SERVER },
        ];
    }

    function test_connectFails(data) {
        change(data.query);
        const got = connectTo(createTemporaryObject(links, test), data.key);
        compare(got.err.kind, data.kind);
        compare(stored(), "");
    }

    // The paths asked so far.
    function asked() {
        const got = { paths: null };
        API._json(server, "", "requests", null, function(err, paths) { got.paths = paths; });
        tryVerify(function() { return got.paths !== null; });
        return got.paths;
    }

    function keyRequests() {
        return asked().filter(function(path) { return path.includes("api-keys"); }).length;
    }

    // Whatever does not answer the ping never sees the key.
    function test_noPongNoKey_data() {
        return [
            { tag: "web page", url: "http://127.0.0.1:18283/web", query: "" },
            { tag: "away", url: server, query: "fail=503" },
            { tag: "other computer", url: server, query: "redirect=http://localhost:18283" }
        ];
    }

    function test_noPongNoKey(data) {
        change(data.query);
        const before = keyRequests();
        const link = createTemporaryObject(links, test);
        const got = answerOf(function(done) { link.connectTo(data.url, "key", done); });
        verify(got.err !== null);
        change("");
        compare(keyRequests(), before);
        compare(stored(), "");
    }

    function test_redirect_data() {
        const ping = "/api/server/ping";
        return [
            { tag: "none", asked: "https://nas", got: "https://nas" + ping, use: "https://nas" },
            { tag: "nothing", asked: "https://nas", got: "", use: "https://nas" },
            { tag: "to https", asked: "http://nas/photos", got: "https://nas/photos" + ping,
              use: "https://nas/photos" },
            // Stored as the widget looks it up later, or the key is never found again.
            { tag: "to https slash", asked: "http://nas", got: "https://nas/" + ping, use: "https://nas" },
            { tag: "to https port", asked: "http://nas:2283", got: "https://nas" + ping, use: "https://nas" },
            { tag: "to http", asked: "https://nas", got: "http://nas" + ping, use: "" },
            { tag: "to http login", asked: "https://nas", got: "http://nas/login", use: "" },
            { tag: "other computer", asked: "https://nas", got: "https://other" + ping, use: "" },
            { tag: "to https elsewise", asked: "http://nas", got: "https://nas/login", use: "" }
        ];
    }

    // One computer, typed in one way and written by Qt in another, as `got`; and others that only
    // look alike.
    function test_sameComputer_data() {
        const same = [
            ["http://xn--mller-kva.de:2283", "http://müller.de:2283"],
            ["http://XN--MLLER-KVA.de", "http://müller.de"],
            ["http://müller.example", "http://xn--mller-kva.example"],
            ["http://127.1:2283", "http://127.0.0.1:2283"],
            ["http://2130706433", "http://127.0.0.1"],
            ["http://[0:0:0:0:0:0:0:1]", "http://[::1]"],
            ["http://[::ffff:7f00:1]", "http://[::ffff:127.0.0.1]"],
            ["http://nas.lan.", "http://nas.lan"],
            ["http://nas.lan", "http://nas.lan."],
            ["https://nas:443", "https://nas"],
            ["http://nas:80", "http://nas"],
            ["http://me:pw@nas", "http://nas"],
            ["http://%6eas", "http://nas"]
        ];
        const other = [
            ["https://muller.de", "https://müller.de"],
            ["https://mueller.example", "https://xn--mller-kva.example"],
            ["https://nas", "https://nas.example.org"],
            ["http://127.1", "http://127.0.0.2"],
            ["http://[::1]", "http://127.0.0.1"],
            ["https://nas@other", "https://nas"],
            ["https://nas", "https://nas@other"]
        ];
        const row = function(isSame) {
            return function(pair) {
                return { tag: pair.join(" "), asked: pair[0], got: pair[1] + "/api/server/ping", isSame: isSame };
            };
        };
        return same.map(row(true)).concat(other.map(row(false)));
    }

    function test_sameComputer(data) {
        compare(!API.redirectTarget(data.asked, data.got).error, data.isSame);
    }

    // With the real Qt: no redirect, however the address is written.
    function test_writtenOtherwise_data() {
        return ["127.1", "2130706433", "0x7f.0.0.1", "127.000.000.001", "%31%32%37.0.0.1"].map(function(host) {
            return { tag: host, url: "http://" + host + ":18283/v4" };
        });
    }

    function test_writtenOtherwise(data) {
        const link = createTemporaryObject(links, test);
        const got = answerOf(function(done) { link.connectTo(data.url, "key", done); });
        compare(got.err, null);
    }

    // The new address as it can be typed, and only one that looks like an address. `got` is where
    // the ping of https://example.org ended, without its path.
    function test_newAddress_data() {
        const rows = [
            ["name", "https://www.example.org", "www.example.org"],
            ["umlaut and port", "https://www.müller.de:8443", "www.müller.de:8443"],
            ["IPv6", "https://[2001:db8::1]:8443", "[2001:db8::1]:8443"],
            ["subfolder", "https://cloud.example.org/Fotos/immich", "cloud.example.org/Fotos/immich"],
            ["default port", "https://www.example.org:443", "www.example.org"],
            ["dot and slash", "https://www.example.org./", "www.example.org"],
            ["user", "https://me:pw@www.example.org", "www.example.org"],
            ["markup", "https://<b>click</b>", ""],
            ["sentence", "https://call%20us", ""],
            ["sentence in the path", "https://a.example/please%20call", ""],
            ["markup in the path", "https://a.example/<b>", ""],
            ["too long", "https://" + "a".repeat(300), ""],
            ["long path", "https://a.example/" + "b".repeat(100), ""],
            ["none", "https://", ""]
        ];
        return rows.map(function(row) {
            return { tag: row[0], got: row[1] + "/api/server/ping", address: row[2] };
        });
    }

    function test_newAddress(data) {
        const error = API.redirectTarget("https://example.org", data.got).error;
        // Immich answered there, so it moved, even where the address cannot be shown.
        compare(error.kind, Errors.ErrorKind.MOVED);
        compare(error.address || "", data.address);
    }

    // Away from home an http address is named only with the warning that nothing is encrypted
    // there. 0.0.0.0 reaches the fake server and counts as away.
    function test_plainMoveAway_data() {
        return [{ tag: "connectTo" }, { tag: "findServer" }];
    }

    function test_plainMoveAway(data) {
        change("redirect=http://0.0.0.0:18283");
        const link = createTemporaryObject(links, test);
        const got = answerOf(function(done) {
            if (data.tag === "connectTo") {
                link.connectTo(server, "key", done);
                return;
            }
            link.findServer(server, done);
        });
        compare(got.err.kind, Errors.ErrorKind.PLAIN_ONLY);
        compare(got.err.address, "http://0.0.0.0:18283/v4");

        compare(answerOf(function(done) { link.connectTo(got.err.address, "key", done); }).err, null);
    }

    // https is shut and http answers, with no redirect: the address is what was typed, so it is
    // named as typed, also with folders that would not be shown for a redirect.
    function test_plainTypedFolder_data() {
        return ["a b", "a%20b", "a%2Fb"].map(function(folder) { return { tag: folder, folder: folder }; });
    }

    function test_plainTypedFolder(data) {
        const typed = "0.0.0.0:18283/" + data.folder + "/v4";
        const link = createTemporaryObject(links, test);
        const got = answerOf(function(done) { link.findServer("  " + typed + " ", done); });
        compare(got.err.kind, Errors.ErrorKind.PLAIN_ONLY);
        compare(got.err.address, "http://" + typed);

        const found = answerOf(function(done) { link.findServer(got.err.address, done); });
        compare(found.err, null);
        compare(answerOf(function(done) { link.connectTo(found.result, "key", done); }).err, null);
    }

    // A name with an umlaut counts as away: in doubt the warning.
    function test_plainMoveUmlaut() {
        const got = "http://m\u00fcller.lan/api/server/ping";
        const error = API.redirectTarget("http://nas", got).error;
        compare(error.kind, Errors.ErrorKind.PLAIN_ONLY);
        compare(error.address, "http://m\u00fcller.lan");
    }

    // Query and fragment are no part of it; http is named, as typing without it means https.
    function test_newHttpAddress() {
        const got = "http://other:80/immich/api/server/ping?from=a#b";
        compare(API.redirectTarget("http://nas", got).error.address, "http://other/immich");
    }

    // An answer from somewhere else than the ping's own path tells no address.
    function test_newPathUnknown() {
        const error = API.redirectTarget("https://example.org", "https://other/login").error;
        compare(error.kind, Errors.ErrorKind.MOVED);
        compare(error.address, "");
    }

    // What the message names, typed in, connects.
    function test_typedNewAddress() {
        change("redirect=http://localhost:18283");
        const link = createTemporaryObject(links, test);
        const moved = connectTo(link, "key").err;
        compare(moved.address, "http://localhost:18283/v4");

        const found = answerOf(function(done) { link.findServer(moved.address, done); });
        compare(found.err, null);
        compare(answerOf(function(done) { link.connectTo(found.result, "key", done); }).err, null);
    }

    // Said when connecting and when looking for the server, and written into no log.
    function test_moved_data() {
        return [{ tag: "connectTo" }, { tag: "findServer" }];
    }

    function test_moved(data) {
        failOnWarning(/localhost/);
        change("redirect=http://localhost:18283");
        const link = createTemporaryObject(links, test);
        const got = answerOf(function(done) {
            if (data.tag === "connectTo") {
                link.connectTo(server, "key", done);
                return;
            }
            link.findServer(server, done);
        });
        compare(got.err.kind, Errors.ErrorKind.MOVED);
        compare(got.err.address, "http://localhost:18283/v4");
    }

    // Without a scheme https is tried first, then http. A new address the first one names wins,
    // whatever the second says. Both are http here: the fake server has no https.
    function test_firstMoveWins_data() {
        return [
            { tag: "second answers", second: "http://localhost:18283/v4" },
            { tag: "second is silent", second: "http://127.0.0.1:1" },
            { tag: "second moved too", second: "http://127.0.0.1:18283/v3" }
        ];
    }

    function test_firstMoveWins(data) {
        change("redirect=http://localhost:18283");
        const link = createTemporaryObject(links, test);
        const got = answerOf(function(done) { link._tryUrls([server, data.second], null, done); });
        compare(got.err && got.err.address, "http://localhost:18283/v4");
        compare(got.result, null);
    }

    // A login page at another computer is not the server's new address.
    function test_movedToNoServer() {
        change("redirect=http://localhost:18283/web?from=");
        const got = connectTo(createTemporaryObject(links, test), "key");
        compare(got.err.kind, Errors.ErrorKind.UNREACHABLE);
    }

    function test_redirect(data) {
        const target = API.redirectTarget(data.asked, data.got);
        compare(target.error ? "" : target.server, data.use);
    }

    function test_usedAddress() {
        const link = createTemporaryObject(links, test);
        const got = { used: "" };
        link.connectTo(server, "key", function(err, lacking, used) { got.used = used; });
        tryCompare(got, "used", server);
    }

    // Scheme and host are written small, or a redirect to the same computer looked like another.
    function test_cleanUrlCase() {
        const link = createTemporaryObject(links, test);
        compare(link.cleanUrl("HTTPS://Photos.Example.ORG:443/Immich/"),
                "https://photos.example.org:443/Immich");
        compare(link.cleanUrl("NAS:2283"), "https://nas:2283");
    }

    // Saves "key" and holds the write; `wanted.is` says whether it still counts.
    function saveHeld(wanted, got) {
        DBus.SessionBus.holdAt = "writePassword";
        createTemporaryObject(stores, test).save(server, "key", function() { got.count++; },
                                                 function() { return wanted.is; });
        tryCompare(DBus.SessionBus.held, "length", 1);
    }

    // Given up while KWallet writes: what was there before stays, and nothing else.
    function test_givenUpWhileWriting_data() {
        return [{ tag: "new entry", before: "" }, { tag: "old key", before: "old" }];
    }

    function test_givenUpWhileWriting(data) {
        if (data.before !== "") {
            store(data.before);
        }
        const wanted = { is: true };
        const got = { count: 0 };
        saveHeld(wanted, got);

        wanted.is = false;
        DBus.SessionBus.release();
        compare(stored(), data.before);
        compare(got.count, 0);
    }

    // The write ran into the time limit: no further try once given up.
    function test_givenUpBetweenTries() {
        const wanted = { is: true };
        const got = { count: 0 };
        saveHeld(wanted, got);
        const before = DBus.SessionBus.writes;

        wanted.is = false;
        DBus.SessionBus.giveUp();
        compare(DBus.SessionBus.writes, before);
        compare(stored(), "");
        compare(got.count, 0);
    }

    function test_notStored() {
        DBus.SessionBus.isLocked = true;
        const got = connectTo(createTemporaryObject(links, test), "key");
        compare(got.err.kind, Errors.ErrorKind.NOT_STORED);
    }

    function test_connectTooLate() {
        const link = createTemporaryObject(links, test);
        link._connecting.limit = 50;
        change("fail=late");
        compare(connectTo(link, "key").err.kind, Errors.ErrorKind.UNREACHABLE);

        // The late answer of the server stores nothing.
        wait(500);
        compare(stored(), "");
    }

    function test_listTooLate() {
        store("key");
        const link = createTemporaryObject(links, test);
        link._listing.limit = 50;
        change("fail=late");
        const got = answerOf(function(done) { link.fetchAlbums(server, done); });
        compare(got.err.kind, Errors.ErrorKind.UNREACHABLE);

        // The late answer of the server changes nothing.
        wait(500);
        compare(got.count, 1);
    }

    function test_checkStored_data() {
        return [
            { tag: "right", key: "key", locked: false, kind: "" },
            { tag: "rejected", key: "nope", locked: false, kind: Errors.ErrorKind.KEY },
            { tag: "none", key: "", locked: false, kind: Errors.ErrorKind.NOT_CONNECTED },
            { tag: "locked", key: "key", locked: true, kind: Errors.ErrorKind.LOCKED }
        ];
    }

    function test_checkStored(data) {
        if (data.key !== "") {
            store(data.key);
        }
        DBus.SessionBus.isLocked = data.locked;

        const link = createTemporaryObject(links, test);
        const got = answerOf(function(done) { link.checkStored(" " + server + "/ ", done); });
        compare(got.err ? got.err.kind : "", data.kind);
    }

    // As long as "Connect" waits: somebody is looking at the card.
    function test_checkTooLate() {
        store("key");
        const link = createTemporaryObject(links, test);
        link._connecting.limit = 50;
        change("fail=late");
        const got = answerOf(function(done) { link.checkStored(server, done); });
        compare(got.err.kind, Errors.ErrorKind.UNREACHABLE);
    }

    function test_lists_data() {
        return [
            { tag: "albums", method: "fetchAlbums", names: ["shared", "second"], field: "albumName" },
            // The first person has no name, the others come in pages.
            { tag: "people", method: "fetchPeople", field: "name",
              names: ["", "Person 1", "Person 2", "Person 3", "Person 4"] },
        ];
    }

    function test_lists(data) {
        store("key");
        const link = createTemporaryObject(links, test);
        const got = answerOf(function(done) { link[data.method](" " + server + "/ ", done); });
        compare(got.err, null);
        compare(got.result.map(function(e) { return e[data.field]; }), data.names);
    }

    function test_listFails_data() {
        const rows = [
            { tag: "none", key: "", locked: false, query: "", kind: Errors.ErrorKind.NOT_CONNECTED },
            { tag: "locked", key: "key", locked: true, query: "", kind: Errors.ErrorKind.LOCKED },
            { tag: "key", key: "nope", locked: false, query: "", kind: Errors.ErrorKind.KEY },
            { tag: "server", key: "key", locked: false, query: "fail=500", kind: Errors.ErrorKind.SERVER },
        ];
        return [].concat(...["fetchAlbums", "fetchPeople"].map(function(method) {
            return rows.map(function(row) {
                return Object.assign({}, row, { tag: method + " " + row.tag, method: method });
            });
        }));
    }

    function test_listFails(data) {
        if (data.key !== "") {
            store(data.key);
        }
        DBus.SessionBus.isLocked = data.locked;
        change(data.query);

        const link = createTemporaryObject(links, test);
        const got = answerOf(function(done) { link[data.method](server, done); });
        compare(got.err.kind, data.kind);
    }

    // The settings page was closed while its request was on the way.
    function test_closedWhileWaiting() {
        failOnWarning(/TypeError|ReferenceError/);
        change("fail=late");
        const link = links.createObject(test);
        const got = { count: 0 };
        link.connectTo(server, "key", function() { got.count++; });
        link.destroy();

        // Past the late answer of the server.
        wait(500);
        compare(got.count, 0);
    }
}
