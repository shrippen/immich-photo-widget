import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API

TestCase {
    id: test
    name: "WidgetState"

    readonly property string server: "http://127.0.0.1:18283/v4"
    readonly property string otherServer: "http://127.0.0.1:18283/v3"

    // As Plasmoid.configuration, with the defaults of main.xml.
    Component {
        id: configs
        QtObject {
            property string serverUrl: ""
            property int keyRevision: 0
            property string viewMode: "slideshow"
            property int refreshInterval: 300
            property int photoCount: 30
            property string contentSource: "recent"
            property string albumId: ""
            property string personId: ""
            property bool shufflePhotos: false
            property bool useAllPhotos: false
            property var hiddenPhotos: []
        }
    }
    Component { id: states; WidgetState {} }
    Component { id: stores; KeyStore {} }

    function init() {
        DBus.SessionBus.reset();
        keep(server, "key");
    }

    function cleanup() {
        change("");
    }

    // Changes the server while the widget runs; "" sets it back.
    function change(query) {
        const got = { done: false };
        API._json(server, "", "change?" + query, null, function() { got.done = true; });
        tryVerify(function() { return got.done; });
    }

    // The paths the server was asked for so far.
    function requests() {
        const got = { paths: null };
        API._json(server, "", "requests", null, function(err, paths) { got.paths = paths; });
        tryVerify(function() { return got.paths !== null; });
        return got.paths;
    }

    function keep(address, key) {
        const got = { done: false };
        createTemporaryObject(stores, test).save(address, key, function() { got.done = true; });
        tryVerify(function() { return got.done; });
    }

    function start(changes) {
        const settings = createTemporaryObject(configs, test, Object.assign({ serverUrl: server }, changes));
        return createTemporaryObject(states, test, { settings: settings });
    }

    function tryStatus(state, status, error) {
        tryCompare(state, "error", error);
        tryCompare(state, "status", status);
    }

    function tryPhotos(state) {
        tryVerify(function() { return state.feed.photos.length === 2; });
        tryStatus(state, WidgetState.Status.READY, Errors.ErrorKind.NONE);
    }

    function test_settingsBecomeTheFeed_data() {
        return [
            { tag: "defaults", changes: {},
              feed: { kind: "recent", ids: "", count: 30, useAll: false, shuffle: false,
                      refreshSeconds: 300, keepsPlace: true } },
            { tag: "albums", changes: { contentSource: "album", albumId: "a,b", personId: "p1" },
              feed: { kind: "album", ids: "a,b" } },
            { tag: "people", changes: { contentSource: "people", albumId: "a", personId: "p1,p2" },
              feed: { kind: "people", ids: "p1,p2" } },
            { tag: "favorites ignore a choice", changes: { contentSource: "favorites", albumId: "a" },
              feed: { kind: "favorites", ids: "" } },
            { tag: "numbers", changes: { photoCount: 7, useAllPhotos: true, refreshInterval: 60 },
              feed: { count: 7, useAll: true, refreshSeconds: 60 } },
            { tag: "shuffle", changes: { shufflePhotos: true }, feed: { shuffle: true, keepsPlace: true } },
            { tag: "photo of the day", changes: { viewMode: "daily" }, feed: { shuffle: true, keepsPlace: false } }
        ];
    }
    function test_settingsBecomeTheFeed(data) {
        const feed = start(data.changes).feed;
        for (const name in data.feed) {
            compare(name === "ids" ? feed.ids.join() : feed[name], data.feed[name], name);
        }
    }

    function test_cleansAddress() {
        const state = start({ serverUrl: " " + server + "/ " });
        compare(state.feed.serverUrl, server);
        tryPhotos(state);
    }

    // Nothing is said while the wallet is asked, and no request leaves without the key.
    function test_waitsForKey() {
        DBus.SessionBus.isHeld = true;
        const before = requests().length;
        const state = start({});
        tryVerify(function() { return DBus.SessionBus.held.length > 0; });
        wait(100);
        compare(state.status, WidgetState.Status.LOADING);
        compare(state.error, Errors.ErrorKind.NONE);
        // The two requests for the log itself.
        compare(requests().length, before + 1);

        DBus.SessionBus.release();
        tryPhotos(state);
    }

    // A frame may come between the key and the list's start: it must not say “not connected”.
    function test_keyBeforeList() {
        keep(server, "key");
        DBus.SessionBus.isHeld = true;
        const state = start();
        wait(50);
        DBus.SessionBus.release();

        compare(state.error, "");
        compare(state.status, WidgetState.Status.LOADING);
        tryPhotos(state);
    }

    function test_noServer() {
        const state = start({ serverUrl: "" });
        tryStatus(state, WidgetState.Status.FAILED, Errors.ErrorKind.NOT_CONNECTED);
        compare(DBus.SessionBus.reads, 0);
    }

    function test_noKey() {
        DBus.SessionBus.entries = {};
        tryStatus(start({}), WidgetState.Status.FAILED, Errors.ErrorKind.NOT_CONNECTED);
    }

    function test_walletLocked_data() {
        return [
            { tag: "locked", wallet: "kdewallet", isLocked: true, isCancelled: false },
            { tag: "refused", wallet: "", isLocked: false, isCancelled: true }
        ];
    }
    function test_walletLocked(data) {
        DBus.SessionBus.wallet = data.wallet;
        DBus.SessionBus.isLocked = data.isLocked;
        DBus.SessionBus.isCancelled = data.isCancelled;
        const state = start({});
        tryStatus(state, WidgetState.Status.FAILED, Errors.ErrorKind.LOCKED);
        compare(state.feed.apiKey, "");

        // "Try again" after unlocking.
        DBus.SessionBus.wallet = "kdewallet";
        DBus.SessionBus.isLocked = false;
        state.retry();
        tryPhotos(state);
    }

    function test_nothingChosen_data() {
        return [
            { tag: "album", source: "album", kind: Errors.ErrorKind.NO_ALBUM },
            { tag: "people", source: "people", kind: Errors.ErrorKind.NO_PERSON }
        ];
    }
    function test_nothingChosen(data) {
        tryStatus(start({ contentSource: data.source }), WidgetState.Status.FAILED, data.kind);
    }

    // One question to the wallet and one search, however many settings arrive at the start.
    // At an address of its own: a search of an earlier test may still be on its way.
    function test_startsOnce() {
        const own = server.replace("v4", "v5");
        keep(own, "key");
        const before = requests().length;
        const state = start({ serverUrl: own });
        tryPhotos(state);
        wait(100);
        compare(DBus.SessionBus.reads, 1);
        compare(requests().slice(before).filter(function(p) { return p === "/v5/api/search/metadata"; }).length, 1);
    }

    function test_loading() {
        const state = start({});
        tryPhotos(state);
        state.retry();
        compare(state.status, WidgetState.Status.LOADING);
        tryPhotos(state);
    }

    function test_errorWithoutPhotos() {
        change("fail=503");
        const state = start({});
        tryStatus(state, WidgetState.Status.FAILED, Errors.ErrorKind.SERVER);
        compare(state.feed.photos.length, 0);
    }

    function test_errorWithPhotos() {
        const state = start({});
        tryPhotos(state);
        change("fail=503");
        state.feed.refresh();
        // The error is still told while the next try is on its way.
        tryStatus(state, WidgetState.Status.FAILED, Errors.ErrorKind.SERVER);
        verify(state.feed.keepsPlace);
        compare(state.feed.photos.length, 2);
    }

    function test_photoCannotBeShown() {
        const state = start({});
        tryPhotos(state);
        state.feed.photoError = Errors.ErrorKind.SERVER;
        tryStatus(state, WidgetState.Status.FAILED, Errors.ErrorKind.SERVER);
    }

    function test_newKey() {
        keep(server, "wrong");
        const state = start({});
        tryStatus(state, WidgetState.Status.FAILED, Errors.ErrorKind.KEY);

        keep(server, "key");
        state.settings.keyRevision++;
        tryPhotos(state);
    }

    // The key of the old server must not go to the new one.
    function test_newServer() {
        keep(otherServer, "other");
        const state = start({});
        tryPhotos(state);

        DBus.SessionBus.isHeld = true;
        state.settings.serverUrl = otherServer;
        compare(state.feed.apiKey, "");
        tryCompare(state, "status", WidgetState.Status.LOADING);
        tryVerify(function() { return state.feed.photos.length === 0; });
        compare(state.error, Errors.ErrorKind.NONE);

        DBus.SessionBus.release();
        tryStatus(state, WidgetState.Status.FAILED, Errors.ErrorKind.KEY);
    }

    function test_lateKeyOfOldServer() {
        keep(otherServer, "other");
        DBus.SessionBus.isHeld = true;
        const state = start({});
        tryVerify(function() { return DBus.SessionBus.held.length === 1; });

        state.settings.serverUrl = otherServer;
        tryVerify(function() { return DBus.SessionBus.held.length === 2; });
        // The new server is answered first, the old one comes late.
        DBus.SessionBus.held.reverse();
        DBus.SessionBus.release();
        tryCompare(state.feed, "apiKey", "other");
    }

    function test_newSource() {
        const state = start({});
        tryPhotos(state);

        state.settings.albumId = "second";
        state.settings.contentSource = "album";
        tryVerify(function() { return state.feed.photos.length === 1; });
        compare(state.feed.photos[0].id, "other-album");
        compare(DBus.SessionBus.reads, 1);
    }

    function test_allHidden() {
        const state = start({ hiddenPhotos: ["own", "other-album"] });
        tryStatus(state, WidgetState.Status.FAILED, Errors.ErrorKind.ALL_HIDDEN);
        state.settings.hiddenPhotos = [];
        tryPhotos(state);
    }

    function test_newChoice() {
        const state = start({ contentSource: "album", albumId: "shared" });
        tryPhotos(state);

        state.settings.albumId = "second";
        tryVerify(function() { return state.feed.photos.length === 1; });
    }
}
