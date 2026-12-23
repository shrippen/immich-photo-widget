import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API

// What goes to the system log. Every expected line is matched whole, so it holds nothing else:
// ignoreWarning() takes one line, failOnWarning() fails on any further one.
TestCase {
    id: test
    name: "ErrorLog"

    // An address and a key that would stand out in a line.
    readonly property string server: "http://localhost:18283/v4"
    readonly property string secret: "secret-key-4711"
    readonly property string dead: "http://127.0.0.1:9"

    Component { id: feeds; PhotoFeed { firstRetry: 50 } }
    Component { id: links; ServerLink {} }
    Component { id: stores; KeyStore {} }
    Component { id: spies; SignalSpy {} }

    function change(query) {
        const got = { done: false };
        API._json(server, "", "change?" + query, null, function() { got.done = true; });
        tryVerify(function() { return got.done; });
    }

    function init() {
        DBus.SessionBus.reset();
        change("");
        failOnWarning(/Immich Photo Widget|localhost|18283|secret|4711/);
    }

    function cleanupTestCase() {
        change("");
    }

    function expectLine(text) {
        const escaped = ("Immich Photo Widget: " + text).replace(/[()]/g, "\\$&");
        ignoreWarning(new RegExp("^" + escaped + "$"));
    }

    function start(changes) {
        return createTemporaryObject(feeds, test, Object.assign({ serverUrl: server, apiKey: secret }, changes));
    }

    // Calls ask(callback) and waits for the answer.
    function answer(ask) {
        const got = { done: false };
        ask(function() { got.done = true; });
        tryVerify(function() { return got.done; });
    }

    function test_list_data() {
        return [
            { tag: "401", changes: {}, query: "", line: "key (HTTP 401)" },
            { tag: "403", changes: { apiKey: "key-without-rights" }, query: "", line: "permission (HTTP 403)" },
            { tag: "404", changes: {}, query: "fail=404", line: "server (HTTP 404)" },
            { tag: "500", changes: {}, query: "fail=500", line: "server (HTTP 500)" },
            { tag: "gone", changes: { apiKey: "key", kind: "album", ids: ["gone"] }, query: "",
              line: "gone (HTTP 400)" },
            { tag: "web page", changes: { serverUrl: server.replace("v4", "web") }, query: "",
              line: "server (unreadable answer)" },
            { tag: "no connection", changes: { serverUrl: dead }, query: "", line: "unreachable (HTTP 0)" },
            { tag: "silent", changes: { serverUrl: server.replace("v4", "silent"), patience: 100 }, query: "",
              line: "unreachable (timeout)" }
        ];
    }

    // Once, however often the widget tries again.
    function test_list(data) {
        change(data.query);
        expectLine(data.line);
        const feed = start(data.changes);
        const spy = createTemporaryObject(spies, test, { target: feed, signalName: "loadingChanged" });
        // Start and end of three tries: ends between two, so no answer outlives the test.
        tryVerify(function() { return spy.count >= 6 && !feed.loading; }, 3000);
    }

    function test_listAgainAfterSuccess() {
        change("fail=500");
        expectLine("server (HTTP 500)");
        const feed = start({ apiKey: "key" });
        tryCompare(feed, "error", Errors.ErrorKind.SERVER);
        change("");
        tryVerify(function() { return feed.photos.length === 2; });

        change("fail=500");
        expectLine("server (HTTP 500)");
        feed.reload();
        tryCompare(feed, "error", Errors.ErrorKind.SERVER);
    }

    function test_photo() {
        const feed = start({ apiKey: "key" });
        tryVerify(function() { return feed.photos.length === 2; });
        const load = function(id) { answer(function(done) { feed.loadPhoto(id, done); }); };

        expectLine("server (HTTP 500)");
        load("failing-one");
        load("failing-two");
        load("own");
        expectLine("server (HTTP 500)");
        load("failing-one");
    }

    // What the server says about the photo stays out.
    function test_archivedPhoto() {
        const feed = start({ apiKey: "key" });
        tryVerify(function() { return feed.photos.length === 2; });
        change("archived=own");
        expectLine("gone (photo not shown)");
        answer(function(done) { feed.checkPhoto("own", done); });
    }

    function test_connect() {
        const link = createTemporaryObject(links, test);
        const connect = function() { answer(function(done) { link.connectTo(server, secret, done); }); };
        expectLine("key (HTTP 401)");
        connect();
        connect();
    }

    function test_settingsList_data() {
        return [
            { tag: "none", key: "", locked: false, line: "notConnected" },
            { tag: "locked", key: secret, locked: true, line: "locked" },
            { tag: "key", key: secret, locked: false, line: "key (HTTP 401)" }
        ];
    }

    function test_settingsList(data) {
        if (data.key !== "") {
            const got = { ok: false };
            createTemporaryObject(stores, test).save(server, data.key, function(ok) { got.ok = ok; });
            tryVerify(function() { return got.ok; });
        }
        DBus.SessionBus.isLocked = data.locked;

        const link = createTemporaryObject(links, test);
        expectLine(data.line);
        answer(function(done) { link.fetchAlbums(server, done); });
        answer(function(done) { link.fetchPeople(server, done); });
    }
}
