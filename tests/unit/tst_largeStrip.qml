import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API
import "../../contents/ui/PictureFormat.js" as Pictures

// The strip of small pictures below the large view.
LargeCase {
    id: test
    name: "LargeStrip"

    Component { id: strips; PhotoStrip { width: 800 } }

    function numbered(count) {
        const ids = [];
        for (let i = 0; i < count; i++) {
            ids.push("photo-" + i);
        }
        return ids;
    }

    function tiles(strip) {
        const found = [];
        function collect(item) {
            if (item.pictureId !== undefined) {
                found.push(item);
            }
            for (const child of item.children) {
                collect(child);
            }
        }
        collect(strip);
        return found;
    }

    function ids(strip) {
        return tiles(strip).map(function(t) { return t.pictureId; });
    }

    function test_stripAsksForSeenOnly() {
        const s = listed(numbered(40));
        const large = openLarge(s);
        const strip = findChild(large, "strip");
        // 800 wide: eight tiles
        compare(strip.shown, 8);
        tryVerify(function() { return s.feed.askedSmall.length === 8; });
        compare(ids(strip), numbered(8));

        // Far into the list: the photo on screen is in the middle, nothing between is asked for.
        s.actions.show("photo-20");
        tryCompare(s.view, "shownId", "photo-20");
        tryVerify(function() { return s.feed.askedSmall.length === 16; });
        compare(ids(strip), numbered(24).slice(16));

        // One step on, one new tile.
        s.actions.next();
        tryCompare(s.view, "shownId", "photo-21");
        tryVerify(function() { return s.feed.askedSmall.length === 17; });
        compare(ids(strip), numbered(25).slice(17));
    }

    // Answers only when the test says so.
    Component {
        id: slowFeeds
        QtObject {
            property var photos: []
            property var waiting: []
            signal photoDue()
            function info(id) {} function askAbout(assetId) {}
            function loadSmall(id, callback) {
                waiting.push(callback);
            }
        }
    }

    function test_stripSixAtATime() {
        const slow = createTemporaryObject(slowFeeds, test,
            { photos: numbered(40).map(function(id) { return { id: id }; }) });
        const strip = keep(createTemporaryObject(strips, test, { feed: slow }));
        tryCompare(slow.waiting, "length", 6);
        wait(100);
        compare(slow.waiting.length, 6);
        slow.waiting.shift()(null, "data:,");
        tryCompare(slow.waiting, "length", 6);
    }

    // Small pictures that did not come, as long as the server is away
    Component {
        id: awayFeeds
        QtObject {
            property var photos: []
            property bool isAway: true
            property int asks: 0
            signal photoDue()
            function info(id) {} function askAbout(assetId) {}
            function loadSmall(id, callback) {
                asks++;
                // One pixel
                callback(isAway ? { kind: "unreachable" } : null, isAway ? null : "data:image/png;base64,"
                    + "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNoaGgAAAMEAYFL09IQAAAAAElFTkSuQmCC");
            }
        }
    }

    function test_stripAsksAgain_data() {
        // The next photo on screen, or the list being back after an outage
        return [{ tag: "next photo" }, { tag: "back" }];
    }

    function test_stripAsksAgain(data) {
        const feed = createTemporaryObject(awayFeeds, test,
            { photos: numbered(3).map(function(id) { return { id: id }; }) });
        // Not in `views`: it goes at the end of the test, before its feed.
        const strip = createTemporaryObject(strips, test, { feed: feed });
        strip.currentId = "photo-0";
        tryCompare(feed, "asks", 3);
        // No answer asks again by itself.
        wait(100);
        compare(feed.asks, 3);

        feed.isAway = false;
        if (data.tag === "back") {
            feed.photoDue();
        } else {
            strip.currentId = "photo-1";
        }
        tryCompare(feed, "asks", 6);
        verify(tiles(strip).every(function(t) { return t.uri !== ""; }));
        // Before its feed goes.
        strip.destroy();
        wait(0);
    }

    // An outage nothing else noticed, e.g. in a pause with every large photo there already.
    function test_stripTriesByItself() {
        const feed = createTemporaryObject(awayFeeds, test,
            { photos: numbered(3).map(function(id) { return { id: id }; }) });
        const strip = createTemporaryObject(strips, test, { feed: feed });
        compare(strip.askEvery, 30000);
        strip.askEvery = 100;
        tryVerify(function() { return feed.asks >= 3; });

        feed.isAway = false;
        tryVerify(function() {
            return tiles(strip).length === 3 && tiles(strip).every(function(t) { return t.uri !== ""; });
        });

        // All are there: nothing is asked for any more.
        const asked = feed.asks;
        wait(300);
        compare(feed.asks, asked);
        strip.destroy();
        wait(0);
    }

    // Tiles ask a moment after they are made; by then the strip can have made them anew.
    function test_stripTileGoneBeforeAsking() {
        const feed = createTemporaryObject(awayFeeds, test,
            { photos: numbered(3).map(function(id) { return { id: id }; }) });
        failOnWarning(/ReferenceError|TypeError/);
        const strip = createTemporaryObject(strips, test, { feed: feed });
        compare(tiles(strip).length, 3);
        strip.width = 0;
        wait(50);
        compare(feed.asks, 0);
        strip.destroy();
        wait(0);
    }

    // A server that takes the request and never answers must not hold the strip.
    function test_smallPictureDeadline() {
        const feed = createTemporaryObject(feeds, test, {
            serverUrl: "http://127.0.0.1:18283/silent", apiKey: "key", patience: 300
        });
        const got = { err: null };
        feed.loadSmall("own", function(err) { got.err = err; });
        tryVerify(function() { return got.err !== null; }, 1500);
        compare(got.err.kind, Errors.ErrorKind.UNREACHABLE);
        compare(got.err.detail, Errors.LogDetail.TIMEOUT);
    }

    function test_stripClickJumps() {
        const s = listed(numbered(5));
        const large = openLarge(s);
        const strip = findChild(large, "strip");
        const last = tiles(strip)[4];
        verify(tiles(strip)[0].isCurrent);
        mouseClick(last);
        tryCompare(s.view, "shownId", "photo-4");
        verify(last.isCurrent);
        compare(last.Accessible.name, "Photo 5 of 5");
        // At the end of the list, as a turn would.
        compare(s.feed.ends, 1);
    }

    // The paths the server was asked for.
    function requests() {
        const got = { paths: null };
        API._json("http://127.0.0.1:18283/v4", "", "requests", null, function(err, paths) { got.paths = paths; });
        tryVerify(function() { return got.paths !== null; });
        return got.paths;
    }

    // The sizes of one photo asked for since then.
    function sizesSince(count, id) {
        return requests().slice(count).filter(function(p) { return p.includes("/" + id + "/"); })
            .map(function(p) { return p.split("size=")[1]; });
    }

    function test_smallPictures_data() {
        return [
            { tag: "with WebP", isReadable: true, sizes: ["thumbnail"] },
            { tag: "without", isReadable: false, sizes: ["thumbnail", "preview"] }
        ];
    }

    function test_smallPictures(data) {
        Pictures.webp.isReadable = data.isReadable;
        const feed = createTemporaryObject(feeds, test, {
            serverUrl: "http://127.0.0.1:18283/v4", apiKey: "key", kind: "favorites", count: 3
        });
        tryVerify(function() { return feed.photos.length === 3; });

        const before = requests().length;
        const strip = keep(createTemporaryObject(strips, test, { feed: feed }));
        tryVerify(function() {
            return tiles(strip).length === 3 && tiles(strip).every(function(t) { return t.uri !== ""; });
        });
        compare(sizesSince(before, "favorite-0001"), data.sizes);
    }

    // It only leaves its tile without: nothing for the log, nothing to tell.
    function test_missingSmallIsQuiet() {
        const feed = createTemporaryObject(feeds, test, {
            serverUrl: "http://127.0.0.1:18283/v4", apiKey: "key", kind: "favorites", count: 3
        });
        tryVerify(function() { return feed.photos.length === 3; });
        failOnWarning(/Immich Photo Widget/);
        for (const id of ["missing-one", "failing-two"]) {
            const got = { err: null };
            feed.loadSmall(id, function(err) { got.err = err; });
            tryVerify(function() { return got.err !== null; });
        }
        compare(feed.error, "");
        compare(feed.photoError, "");
    }
}
