import QtQuick
import QtTest
import "../../contents/ui"

// What the strip asks the feed about its photos, so that a screen reader can say what they show.
TestCase {
    id: test
    name: "StripWords"
    when: windowShown
    width: 800
    height: 200
    visible: true

    readonly property string server: "http://127.0.0.1:18283/v4"

    Component { id: feeds; PhotoFeed {} }
    Component { id: strips; PhotoStrip { width: 800 } }
    // Tells a place for the photos it was asked about.
    Component {
        id: fakes
        FakeFeed {
            property var places: ({})
            function info(id) {
                return places[id] || null;
            }
            function askAbout(assetId) {
                const known = Object.assign({}, places);
                known[assetId] = { taken: "", place: "Place of " + assetId, people: [] };
                places = known;
            }
        }
    }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function change(query) {
        const request = new XMLHttpRequest();
        request.open("GET", server + "/api/change?" + query, false);
        request.send();
    }

    // E.g. the strip reading a feed it does not have yet.
    function init() {
        failOnWarning(/TypeError|ReferenceError/);
    }

    function cleanup() {
        change("");
    }

    function makeFeed() {
        const feed = createTemporaryObject(feeds, test, { serverUrl: server, apiKey: "key",
                                                          firstRetry: 200 });
        tryVerify(function() { return feed.photos.length > 1; });
        return feed;
    }

    // The strip with the keyboard on a tile that is not the photo on screen.
    function focusOther(feed, shown) {
        const strip = createTemporaryObject(strips, test, { feed: feed });
        // After the feed, as in LargePhoto: createObject would set it first, by name.
        strip.currentId = shown;
        waitForRendering(strip, 100);
        const tiles = [];
        (function walk(item) {
            if (item.pictureId !== undefined && item.isCurrent === false) {
                tiles.push(item);
            }
            for (const child of item.children) {
                walk(child);
            }
        })(strip);
        tiles[0].forceActiveFocus(Qt.TabFocusReason);
        return tiles[0];
    }

    // E.g. paused, and the photo on screen is no longer among the newest.
    function test_shownIsKept() {
        const feed = makeFeed();
        const shown = feed.photos[0].id;
        feed.lookUp(shown);
        tryVerify(function() { return feed.info(shown) !== null; });
        feed.toggleFavorite(shown, function() {});
        focusOther(feed, shown);

        change("removed=" + shown);
        feed.refresh();
        tryVerify(function() { return !feed.photos.some(function(p) { return p.id === shown; }); });

        verify(feed.info(shown) !== null, "date and place forgotten");
        verify(feed.isFavorite(shown), "heart forgotten");
    }

    // Enter on a tile jumps there: the focused tile then stands for another photo.
    function test_newPhotoInTile() {
        const feed = createTemporaryObject(fakes, test);
        const ids = [];
        for (let i = 1; i <= 30; i++) {
            ids.push("p" + i);
        }
        feed.list(ids);
        const tile = focusOther(feed, "p15");
        const before = tile.pictureId;

        const strip = tile.parent.parent;
        strip.currentId = "p25";

        verify(tile.pictureId !== before && tile.activeFocus);
        tryVerify(function() { return tile.Accessible.name.includes("Place of " + tile.pictureId); },
                  1000, tile.Accessible.name);
    }

    function test_shownIsAskedAgain() {
        const feed = makeFeed();
        const shown = feed.photos[0].id;
        change("fail=500&once=1&only=" + shown);
        feed.lookUp(shown);
        focusOther(feed, shown);

        tryVerify(function() { return feed.info(shown) !== null; });
    }
}
