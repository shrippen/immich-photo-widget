import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API

TestCase {
    id: test
    name: "PhotoFeed"

    readonly property string server: "http://127.0.0.1:18283/v4"

    Component { id: feeds; PhotoFeed { firstRetry: 200 } }
    Component { id: spies; SignalSpy {} }

    function start(changes) {
        return createTemporaryObject(feeds, test, Object.assign({ serverUrl: server, apiKey: "key" }, changes));
    }

    function test_unchangedListStays() {
        const feed = start({ shuffle: true });
        tryVerify(function() { return feed.photos.length === 2; });
        const spy = createTemporaryObject(spies, test, { target: feed, signalName: "photosChanged" });
        feed.refresh();
        tryCompare(feed, "loading", false);
        compare(spy.count, 0);
    }

    function test_largeLibraryStaysSmall() {
        const feed = start({ kind: "favorites", useAll: true, maxPhotos: 400 });
        tryVerify(function() { return feed.photos.length === 250; });
        feed.reachedEnd();
        tryVerify(function() { return feed.photos.length === 400; });
        compare(feed.photos[399].id, "favorite-0499");

        // A refresh would throw the slideshow back to the first photo.
        feed.refresh();
        verify(!feed.loading);

        feed.reachedEnd();
        tryVerify(function() { return feed.photos[399].id === "favorite-0599"; });
        feed.reachedEnd();
        tryVerify(function() { return feed.photos[0].id === "favorite-0000"; });
    }

    function test_photosStayWhenOffline() {
        const feed = start({ kind: "random" });
        tryVerify(function() { return feed.photos.length === 2; });
        feed._source.settings.server = "http://127.0.0.1:9";
        feed.reachedEnd();
        tryCompare(feed, "error", API.ErrorKind.UNREACHABLE);
        compare(feed.photos.length, 2);
    }

    function test_triesAgain() {
        const feed = start({ serverUrl: "http://127.0.0.1:9" });
        tryCompare(feed, "error", API.ErrorKind.UNREACHABLE);
        const spy = createTemporaryObject(spies, test, { target: feed, signalName: "loadingChanged" });
        tryVerify(function() { return spy.count >= 2; });
    }

    function test_asksForWhatIsMissing_data() {
        return [
            { tag: "no key", changes: { apiKey: "" }, kind: API.ErrorKind.NOT_CONNECTED },
            { tag: "no album", changes: { kind: "album" }, kind: API.ErrorKind.NO_ALBUM },
            { tag: "no person", changes: { kind: "people" }, kind: API.ErrorKind.NO_PERSON }
        ];
    }
    function test_asksForWhatIsMissing(data) {
        const feed = start(data.changes);
        tryCompare(feed, "error", data.kind);
        verify(!feed.loading);
    }

    // The key must not end up in the server's log.
    function test_keyIsInNoAddress() {
        const feed = start({});
        tryVerify(function() { return feed.photos.length === 2; });
        const got = { uri: "" };
        feed.loadPhoto("own", function(err, uri) { got.uri = uri; });
        tryVerify(function() { return got.uri.startsWith("data:image/png;base64,"); });

        const log = { paths: null };
        API._json(server, "", "requests", null, function(err, paths) { log.paths = paths; });
        tryVerify(function() { return log.paths !== null; });
        verify(log.paths.some(function(p) { return p.includes("/assets/own/"); }));
        compare(log.paths.filter(function(p) { return p.toLowerCase().includes("apikey"); }), []);
    }
}
