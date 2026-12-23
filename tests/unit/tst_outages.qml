import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API

// A server that fails in one way and then in another, e.g. while Immich starts again. Whatever
// the order: the list is never called empty, and it is complete once the server is back.
TestCase {
    id: test
    name: "Outages"

    readonly property string server: "http://127.0.0.1:18283/v4"
    // Enough turns for all batches of the largest source.
    readonly property int maxTurns: 10
    readonly property int never: 3600000

    // `only` hits one album or person, the others still answer.
    readonly property var outages: [
        "fail=401", "fail=404", "fail=503", "fail=late",
        "fail=404&only=second", "fail=503&only=second", "fail=404&only=shared", "fail=503&only=shared"
    ]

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
        until(function() { return feed._source !== null || feed.error !== API.ErrorKind.NONE; });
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
        for (let i = 0; i < maxTurns && (idsOf(feed) !== all || feed.error !== API.ErrorKind.NONE); i++) {
            turn(feed);
        }
        compare(feed.error, API.ErrorKind.NONE);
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
                    change(outage);
                    turn(feed);
                    const at = first + " then " + second;
                    verify(feed.photos.length > 0, at + ": no photos left");
                    verify(feed.error !== API.ErrorKind.EMPTY, at + ": called empty");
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
                verify(feed.error !== API.ErrorKind.EMPTY, first + " then " + second + ": called empty");
                change("");
                complete(feed, all);
                feed.destroy();
            }
        }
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
