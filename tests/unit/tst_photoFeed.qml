import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors

FeedCase {
    id: test
    name: "PhotoFeed"

    Component { id: feeds; PhotoFeed { firstRetry: 200 } }
    Component { id: spies; SignalSpy {} }

    function has(feed, id) {
        return feed.photos.some(function(p) { return p.id === id; });
    }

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

    // A library can have far more photos than the list holds.
    function test_marksStaySmall() {
        const feed = start({ kind: "favorites", useAll: true, maxPhotos: 100 });
        tryVerify(function() { return feed.photos.length === 250; });
        // On screen, but in no list: the photo of the day can be an older one.
        feed.lookUp("own");
        tryVerify(function() { return marksKept(feed) === 251; });

        feed.reachedEnd();
        tryVerify(function() { return has(feed, "favorite-0499"); });
        compare(marksKept(feed), feed.photos.length + 1);
        verify(feed.isFavorite("favorite-0499"));
        compare(feed.isFavorite("favorite-0000"), false);
    }

    // A list asked for before the heart was pressed knows nothing of it.
    function test_lateListKeepsHeart() {
        const feed = start({});
        tryVerify(function() { return feed.photos.length === 2; });
        verify(!feed.isFavorite("own"));

        change("slow_list=1");
        feed.refresh();
        let done = null;
        feed.toggleFavorite("own", function(err) { done = err; });
        tryVerify(function() { return done === null && !feed.loading; });
        verify(feed.isFavorite("own"));

        // A list asked for afterwards counts again.
        change("");
        feed.refresh();
        tryCompare(feed, "loading", false);
        verify(!feed.isFavorite("own"));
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
        // From the top again, behind the photo that is on screen.
        tryVerify(function() { return feed.photos[1].id === "favorite-0000"; });
        compare(feed.photos[0].id, "favorite-0599");
    }

    function test_photosStayWhenOffline() {
        const feed = start({ kind: "random" });
        tryVerify(function() { return feed.photos.length === 2; });
        moveServer(feed, "http://127.0.0.1:9");
        feed.reachedEnd();
        tryCompare(feed, "error", Errors.ErrorKind.UNREACHABLE);
        compare(feed.photos.length, 2);
    }

    function test_triesAgain() {
        const feed = start({ serverUrl: "http://127.0.0.1:9" });
        tryCompare(feed, "error", Errors.ErrorKind.UNREACHABLE);
        const spy = createTemporaryObject(spies, test, { target: feed, signalName: "loadingChanged" });
        tryVerify(function() { return spy.count >= 2; });
    }

    function test_asksForWhatIsMissing_data() {
        return [
            { tag: "no key", changes: { apiKey: "" }, kind: Errors.ErrorKind.NOT_CONNECTED },
            { tag: "no album", changes: { kind: "album" }, kind: Errors.ErrorKind.NO_ALBUM },
            { tag: "no person", changes: { kind: "people" }, kind: Errors.ErrorKind.NO_PERSON }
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

        const paths = requests();
        verify(paths.some(function(p) { return p.includes("/assets/own/"); }));
        compare(paths.filter(function(p) { return p.toLowerCase().includes("apikey"); }), []);
    }

    // Archived photos leave and new ones come, whatever the source. A slideshow goes round meanwhile.
    function test_listFollowsServer_data() {
        return [
            { tag: "album v2", server: "v2", changes: {} },
            { tag: "shuffled album v2", server: "v2", changes: { shuffle: true } },
            { tag: "shuffled album v3", server: "v3", changes: { shuffle: true } },
            { tag: "album v4", server: "v4", changes: {} }
        ];
    }
    function test_listFollowsServer(data) {
        const feed = start(Object.assign({
            serverUrl: server.replace("v4", data.server), kind: "album", ids: ["shared"]
        }, data.changes));
        tryVerify(function() { return feed.photos.length === 2; });

        change("archived=own&added=1");
        for (let i = 0; i < 4; i++) {
            feed.refresh();
            tryCompare(feed, "loading", false);
            feed.reachedEnd();
            tryCompare(feed, "loading", false);
        }
        verify(has(feed, "late"));
        verify(!has(feed, "own"));
    }

    function test_largeLibraryFollowsServer() {
        const feed = start({ kind: "favorites", useAll: true });
        tryVerify(function() { return feed.photos.length === 250; });
        feed.reachedEnd();
        tryVerify(function() { return feed.photos.length === 500; });
        change("archived=favorite-0001");
        for (let i = 0; i < 4; i++) {
            feed.refresh();
            feed.reachedEnd();
            tryCompare(feed, "loading", false);
        }
        verify(!has(feed, "favorite-0001"));
    }

    // A short failure in the middle does not start the library over.
    function test_goesOnAfterFailure() {
        const feed = start({ kind: "favorites", useAll: true });
        tryVerify(function() { return feed.photos.length === 250; });
        change("fail=503");
        feed.reachedEnd();
        tryCompare(feed, "error", Errors.ErrorKind.SERVER);
        change("");
        tryVerify(function() { return feed.photos.length === 500; });
    }

    // The connection hangs, e.g. after sleep.
    function test_silentServer() {
        const feed = start({ serverUrl: server.replace("v4", "silent"), patience: 300 });
        tryCompare(feed, "error", Errors.ErrorKind.UNREACHABLE, 1000);
    }

    // Nothing is dropped before it was shown.
    function test_trimKeepsNewPhotos() {
        const feed = start({ kind: "favorites", useAll: true, maxPhotos: 100 });
        tryVerify(function() { return feed.photos.length === 250; });
        feed.reachedEnd();
        tryVerify(function() { return has(feed, "favorite-0250") && has(feed, "favorite-0499"); });
    }

    // A proxy answers 404 while Immich starts.
    function test_comesBackAfterMissing() {
        change("fail=404");
        const feed = start({});
        tryCompare(feed, "error", Errors.ErrorKind.SERVER);
        change("");
        tryVerify(function() { return feed.photos.length === 2; }, 3000);
        compare(feed.error, Errors.ErrorKind.NONE);
    }

    function test_goneAlbumStaysGone() {
        const feed = start({ kind: "album", ids: ["gone"], patience: 300 });
        tryCompare(feed, "error", Errors.ErrorKind.GONE);
        // Long enough for the next tries to run into the time limit.
        wait(1500);
        compare(feed.error, Errors.ErrorKind.GONE);
    }

    // A damaged photo arrives well; only the views know that it cannot be shown.
    function test_loadedIsNotShown() {
        const feed = start({});
        tryVerify(function() { return feed.photos.length === 2; });
        feed.photoError = Errors.ErrorKind.SERVER;
        const got = { done: false };
        feed.loadPhoto("damaged-one", function() { got.done = true; });
        tryVerify(function() { return got.done; });
        compare(feed.photoError, Errors.ErrorKind.SERVER);
    }

    // The widget was removed while its photos were on the way.
    function test_closedWhileLoading() {
        failOnWarning(/TypeError|ReferenceError/);
        change("fail=late");
        const feed = feeds.createObject(test, { serverUrl: server, apiKey: "key" });
        tryCompare(feed, "loading", true);
        feed.destroy();

        // Past the late answer of the server.
        wait(500);
    }
}
