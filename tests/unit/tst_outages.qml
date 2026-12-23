import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API

// A server that fails in one way and then in another, e.g. while Immich starts again. Whatever
// the order: no photo is lost while the server is away, and the list is complete once it is back.
TestCase {
    id: test
    name: "Outages"

    readonly property string server: "http://127.0.0.1:18283/v4"
    // Enough turns for all batches of the largest source.
    readonly property int maxTurns: 10
    readonly property int never: 3600000

    // `only` hits one album or person, the others still answer; with 404 it is deleted.
    readonly property var outages: [
        "fail=401", "fail=404", "fail=503", "fail=late",
        "fail=404&only=second", "fail=503&only=second", "fail=404&only=shared", "fail=503&only=shared"
    ]

    // What is left without "shared" is empty: rightly called so.
    function canEmpty(source, outage) {
        return source.tag === "album and an empty one" && outage === "fail=404&only=shared";
    }

    // The test itself decides when to try again.
    Component { id: feeds; PhotoFeed { firstRetry: test.never; patience: 100 } }

    // tryVerify looks every 50 ms only, too slow for this many turns.
    function until(isDone) {
        const end = Date.now() + 5000;
        while (!isDone() && Date.now() < end) {
            wait(1);
        }
        verify(isDone());
    }

    function settle(feed) {
        until(function() { return !feed.loading; });
    }

    function change(query) {
        const got = { done: false };
        API._json(server, "", "change?" + query, null, function() { got.done = true; });
        until(function() { return got.done; });
    }

    function cleanup() {
        change("");
    }

    function idsOf(feed) {
        return feed.photos.map(function(p) { return p.id; }).sort().join();
    }

    function start(changes) {
        const feed = createTemporaryObject(feeds, test, Object.assign({ serverUrl: server, apiKey: "key" }, changes));
        until(function() { return feed._source !== null || feed.error !== Errors.ErrorKind.NONE; });
        settle(feed);
        return feed;
    }

    // What the timers and the slideshow do in the long run.
    function turn(feed) {
        if (feed._retry.running) {
            feed._retry.triggered();
        } else {
            feed.refresh();
            settle(feed);
            feed.reachedEnd();
        }
        settle(feed);
    }

    function complete(feed, all) {
        for (let i = 0; i < maxTurns && (idsOf(feed) !== all || feed.error !== Errors.ErrorKind.NONE); i++) {
            turn(feed);
        }
        compare(feed.error, Errors.ErrorKind.NONE);
        compare(idsOf(feed), all);
    }

    function sources() {
        return [
            { tag: "albums", changes: { kind: "album", ids: ["shared", "second"] } },
            { tag: "album and an empty one", changes: { kind: "album", ids: ["shared", "bare"] } },
            { tag: "people", changes: { kind: "people", ids: ["shared", "second"] } },
            { tag: "recent", changes: {} },
            { tag: "random", changes: { kind: "random" } },
            { tag: "favorites", changes: { kind: "favorites", useAll: true } }
        ];
    }

    function everything(changes) {
        const feed = start(changes);
        while (feed.photos.length % 250 === 0) {
            feed.reachedEnd();
            settle(feed);
        }
        return idsOf(feed);
    }

    function test_whileRunning_data() { return sources(); }
    function test_whileRunning(data) {
        const all = everything(data.changes);
        const feed = start(data.changes);
        for (const first of outages) {
            for (const second of outages) {
                for (const outage of [first, second]) {
                    const at = first + " then " + second;
                    const before = idsOf(feed);
                    const wasEmpty = feed.photos.length === 0;
                    change(outage);
                    turn(feed);
                    if (canEmpty(data, outage)) {
                        compare(feed.error, Errors.ErrorKind.EMPTY, at);
                        continue;
                    }
                    verify(wasEmpty || feed.photos.length > 0, at + ": no photos left");
                    verify(feed.error !== Errors.ErrorKind.EMPTY, at + ": called empty");
                    verify(feed.error !== Errors.ErrorKind.GONE, at + ": called gone");
                    if (!outage.includes("only")) {
                        compare(idsOf(feed), before, at);
                    }
                }
                change("");
                complete(feed, all);
            }
        }
    }

    function test_atStart_data() { return sources(); }
    function test_atStart(data) {
        const all = everything(data.changes);
        for (const first of outages) {
            for (const second of outages) {
                change(first);
                const feed = start(data.changes);
                change(second);
                turn(feed);
                const isEmpty = feed.error === Errors.ErrorKind.EMPTY;
                verify(!isEmpty || canEmpty(data, first) || canEmpty(data, second),
                       first + " then " + second + ": called empty");
                change("");
                complete(feed, all);
                feed.destroy();
            }
        }
    }

    // Nothing of a deleted album stays on screen.
    function test_deletedAlbum() {
        const feed = start({ kind: "album", ids: ["shared"] });
        compare(feed.photos.length, 2);
        change("fail=404&only=shared");
        turn(feed);
        compare(feed.error, Errors.ErrorKind.GONE);
        compare(feed.photos.length, 0);
    }

    function test_deletedAndArchived() {
        const feed = start({ kind: "album", ids: ["shared", "deleted"] });
        compare(feed.photos.length, 2);
        change("archived=own,daughters");
        turn(feed);
        compare(feed.error, Errors.ErrorKind.EMPTY);
        compare(feed.photos.length, 0);
    }

    // The photo of the day has no place in the list to keep: it need not wait for the end.
    function test_deletedAlbumOfTheDay() {
        const feed = start({ kind: "album", ids: ["shared"], shuffle: true, keepsPlace: false });
        compare(feed.photos.length, 2);
        change("fail=404&only=shared");
        feed.refresh();
        settle(feed);
        compare(feed.error, Errors.ErrorKind.GONE);
        compare(feed.photos.length, 0);
    }

    // The photo on screen was archived while its album was away.
    function test_albumComesBack() {
        const feed = start({ kind: "album", ids: ["shared"], shuffle: true });
        const last = feed.photos[feed.photos.length - 1].id;
        change("fail=404&only=shared");
        feed.refresh();
        feed.reachedEnd();
        settle(feed);
        compare(feed.error, Errors.ErrorKind.GONE);
        change("archived=" + last);
        turn(feed);
        compare(feed.photos.length, 1);
        verify(feed.photos[0].id !== last);
    }

    // The server is back just after it called the album gone.
    function test_backInTheMeantime() {
        const feed = start({ kind: "album", ids: ["shared", "second"] });
        const all = idsOf(feed);
        change("fail=404&only=shared&once=1");
        turn(feed);
        compare(feed.error, Errors.ErrorKind.NONE);
        compare(idsOf(feed), all);
    }

    // Otherwise the photo of the day would change.
    function test_photoIsNotGone() {
        const feed = start({});
        change("fail=404");
        const got = {};
        feed.checkPhoto("own", function(err) { got.check = err.kind; });
        feed.loadPhoto("own", function(err) { got.load = err.kind; });
        until(function() { return got.check !== undefined && got.load !== undefined; });
        compare(got.check, Errors.ErrorKind.SERVER);
        compare(got.load, Errors.ErrorKind.SERVER);
    }

    // Two requests at once would mix an old list into the new one.
    function test_oneRequestAtATime() {
        change("fail=503");
        const feed = start({});
        verify(feed._retry.running);
        change("");
        feed._source = { streams: [] };
        feed.refresh();
        verify(feed.loading);
        verify(!feed._retry.running);
        settle(feed);
    }
}
