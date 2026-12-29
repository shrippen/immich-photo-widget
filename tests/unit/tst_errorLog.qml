import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/Database.js" as Database
import "../../contents/ui/PictureFormat.js" as Pictures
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

        // Nothing was changed, so this is the same failure: no second line.
        change("fail=500");
        feed.reload();
        tryCompare(feed, "error", Errors.ErrorKind.SERVER);
    }

    function test_listAfterNewSettings() {
        expectLine("unreachable (HTTP 0)");
        const feed = start({ serverUrl: dead });
        tryCompare(feed, "error", Errors.ErrorKind.UNREACHABLE);

        expectLine("unreachable (HTTP 0)");
        feed.serverUrl = "http://127.0.0.1:10";
        tryCompare(feed, "loading", true);
        tryCompare(feed, "loading", false);
    }

    function test_photoAfterNewSettings() {
        const feed = start({ apiKey: "key" });
        tryVerify(function() { return feed.photos.length === 2; });
        const load = function() { answer(function(done) { feed.loadPhoto("failing-one", done); }); };

        expectLine("server (HTTP 500)");
        load();
        feed.count = 10;
        expectLine("server (HTTP 500)");
        load();
    }

    Component { id: logs; ErrorLog { repeatAfter: 200 } }

    // Each cause once in a while, also when two take turns.
    function test_repeats() {
        const log = createTemporaryObject(logs, test);
        const server = { kind: Errors.ErrorKind.SERVER, detail: "HTTP 500" };
        const key = { kind: Errors.ErrorKind.KEY, detail: "HTTP 401" };

        expectLine("server (HTTP 500)");
        expectLine("key (HTTP 401)");
        log.report(server);
        log.report(key);
        log.report(server);
        log.report(key);

        wait(300);
        expectLine("server (HTTP 500)");
        log.report(server);
    }

    // Once, and with the reason, else "without a connection the widget is empty" has no trace.
    function test_database() {
        const ask = function() {
            return Database.run(function(tx) { tx.executeSql("SELECT id FROM no_such_table"); });
        };
        ignoreWarning(/^Immich Photo Widget: database \(.*no_such_table.*\)$/);
        verify(!ask());
        verify(!ask());
    }

    // A folder names the user.
    function test_databaseWithoutPath() {
        ignoreWarning(/^Immich Photo Widget: database \(can't create path …\)$/);
        verify(!Database.run(function() { throw new Error("can't create path /home/theo/My data/x"); }));
    }

    Component { id: faders; PhotoFader { width: 20; height: 20 } }

    function test_silentPhoto() {
        const feed = start({ apiKey: "key" });
        tryVerify(function() { return feed.photos.length === 2; });
        const fader = createTemporaryObject(faders, test, { feed: feed, timeout: 50 });

        expectLine("unreachable (timeout)");
        fader.show("slow-one");
        tryCompare(feed, "photoError", Errors.ErrorKind.UNREACHABLE);
        // Past the late answer of the server.
        wait(800);
    }

    function test_brokenPicture() {
        const feed = start({ apiKey: "key" });
        tryVerify(function() { return feed.photos.length === 2; });
        const fader = createTemporaryObject(faders, test, { feed: feed });
        const spy = createTemporaryObject(spies, test, { target: fader, signalName: "skipped" });

        expectLine("server (unreadable picture)");
        fader.show("damaged-one");
        tryCompare(spy, "count", 1);
    }

    // Without qt6-imageformats a WebP photo is skipped, and the line says what helps.
    function test_webpNotSupported() {
        const feed = start({ apiKey: "key" });
        tryVerify(function() { return feed.photos.length === 2; });
        const fader = createTemporaryObject(faders, test, { feed: feed });
        const spy = createTemporaryObject(spies, test, { target: fader, signalName: "skipped" });

        Pictures.webp.isReadable = false;
        failOnWarning(/data:/);
        expectLine("server (picture format webp not supported, install qt6-imageformats)");
        fader.show("webp-one");
        tryCompare(spy, "count", 1);
        Pictures.webp.isReadable = null;
    }

    Component {
        id: states
        WidgetState {
            settings: QtObject {
                property string serverUrl: test.server
                property int keyRevision: 0
                property string viewMode: "slideshow"
                property string contentSource: "recent"
                property string albumId: ""
                property string personId: ""
                property int photoCount: 30
                property bool useAllPhotos: false
                property var hiddenPhotos: []
                property bool shufflePhotos: false
                property int refreshInterval: 300
            }
        }
    }

    function keep(url) {
        const got = { ok: false };
        createTemporaryObject(stores, test).save(url, secret, function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
    }

    function test_lockedWallet() {
        keep(server);
        keep(server + "0");
        DBus.SessionBus.isLocked = true;
        expectLine("locked");
        const state = createTemporaryObject(states, test);
        tryCompare(state, "error", Errors.ErrorKind.LOCKED);
        // Asked again: still one line.
        state.retry();
        tryCompare(state, "status", WidgetState.Status.FAILED);

        expectLine("locked");
        state.settings.serverUrl = server + "0";
        tryCompare(state, "error", Errors.ErrorKind.LOCKED);
        wait(100);
    }

    function test_photo() {
        const feed = start({ apiKey: "key" });
        tryVerify(function() { return feed.photos.length === 2; });
        const load = function(id) { answer(function(done) { feed.loadPhoto(id, done); }); };

        expectLine("server (HTTP 500)");
        load("failing-one");
        load("failing-two");
        // A photo that loads in between does not make the broken one news again.
        load("own");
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

    // The same failure at another server is news.
    function test_otherServerConnect() {
        const link = createTemporaryObject(links, test);
        const connect = function(url) { answer(function(done) { link.connectTo(url, secret, done); }); };
        expectLine("key (HTTP 401)");
        connect(server);
        expectLine("key (HTTP 401)");
        connect(server.replace("v4", "v3"));
    }

    function test_otherServerList() {
        const link = createTemporaryObject(links, test);
        const list = function(url) { answer(function(done) { link.fetchAlbums(url, done); }); };
        expectLine("notConnected");
        list(server);
        // Written differently, still the same server.
        list(server + "/");
        expectLine("notConnected");
        list(server.replace("v4", "v3"));
    }
}
