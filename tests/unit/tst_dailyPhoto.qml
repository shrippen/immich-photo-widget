import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/DailyStore.js" as Store

TestCase {
    id: test
    name: "DailyPhoto"
    when: windowShown
    width: 200
    height: 150
    visible: true

    Component { id: feeds; FakeFeed {} }
    Component { id: views; DailyPhotoView { anchors.fill: parent } }

    // Ids of their own for each run: the store outlives it.
    readonly property string run: String(Date.now())

    function names(prefix) {
        const out = [];
        for (let i = 0; i < 50; i++) {
            out.push(prefix + i);
        }
        return out;
    }

    function start(widget, ids, source) {
        const feed = createTemporaryObject(feeds, test);
        feed.list(ids);
        const view = createTemporaryObject(views, test, {
            feed: feed, widgetId: run + widget, sourceId: source || "recent"
        });
        tryVerify(function() { return view.shownId !== ""; });
        return { feed: feed, view: view };
    }

    function test_staysOverRestart() {
        const first = start("restart", names("a")).view.shownId;
        compare(start("restart", names("a")).view.shownId, first);
    }

    // Each widget remembers its own photo.
    function test_twoWidgets() {
        const first = start("left", names("a")).view.shownId;
        start("right", names("b"));
        compare(start("left", names("a")).view.shownId, first);
    }

    // A source like "Random" brings another list each time.
    function test_staysWithNewList() {
        const s = start("list", names("a"));
        const first = s.view.shownId;
        s.feed.list(names("b"));
        wait(300);
        compare(s.view.shownId, first);
    }

    function test_otherSource() {
        const s = start("source", names("a"));
        s.view.sourceId = "album";
        s.feed.listSource = "album";
        s.feed.list(names("b"));
        tryVerify(function() { return s.view.shownId.startsWith("b"); });
    }

    Component { id: realFeeds; PhotoFeed {} }

    // The view hears of a new source before the feed has emptied its list.
    function test_oldListNewSource() {
        const feed = createTemporaryObject(realFeeds, test, {
            serverUrl: "http://127.0.0.1:18283/v4", apiKey: "key"
        });
        tryVerify(function() { return feed.photos.length > 0; });
        const view = createTemporaryObject(views, test, {
            feed: feed, widgetId: run + "race", sourceId: feed.serverUrl + " recent"
        });
        tryVerify(function() { return view.shownId !== ""; });

        // This order, as if the view's binding came first.
        view.sourceId = feed.serverUrl + " favorites";
        feed.kind = "favorites";

        tryVerify(function() { return view.shownId.startsWith("favorite-"); });
        verify(Store.load(run + "race", view.sourceId, Store.dayOf(new Date(), 0)).startsWith("favorite-"));
    }

    Component { id: faders; PhotoFader { width: 20; height: 20 } }

    function loadedFeed() {
        const feed = realFeeds.createObject(test, { serverUrl: "http://127.0.0.1:18283/v4", apiKey: "key" });
        tryVerify(function() { return feed.photos.length > 0; });
        return feed;
    }

    // The view was closed while its photo was on the way.
    function test_closedWhileShowing() {
        failOnWarning(/TypeError|ReferenceError/);
        const feed = loadedFeed();
        const fader = faders.createObject(test, { feed: feed });
        fader.show("slow-one");
        fader.destroy();

        // Past the late answer of the server.
        wait(1000);
        feed.destroy();
    }

    // The widget was removed while a photo was on the way. A slow one: destroy() takes effect only
    // later, and a quick answer would still find the widget there.
    function test_removedWhileLoading() {
        failOnWarning(/TypeError|ReferenceError/);
        const feed = loadedFeed();
        const got = { count: 0 };
        feed.loadPhoto("slow-failing-one", function() { got.count++; });
        feed.destroy();

        // Past the late answer of the server.
        wait(1000);
        compare(got.count, 0);
    }

    function test_closedWhileChecking() {
        failOnWarning(/TypeError|ReferenceError/);
        const feed = loadedFeed();
        const source = feed.chosenSource;
        Store.save(run + "checking", source, Store.dayOf(new Date(), 0), "own");
        // Asks at once whether the stored photo is still there.
        const view = views.createObject(test, { feed: feed, widgetId: run + "checking", sourceId: source });
        view.destroy();

        wait(500);
        feed.destroy();
    }

    function test_deletedPhoto() {
        Store.save(run + "deleted", "recent", Store.dayOf(new Date(), 0), "missing-photo");
        verify(start("deleted", names("a")).view.shownId.startsWith("a"));
    }

    // One photo the server cannot deliver must not leave the widget empty all day.
    function test_failingPhoto() {
        Store.save(run + "failing", "recent", Store.dayOf(new Date(), 0), "failing-photo");
        verify(start("failing", ["failing-photo", "a1", "a2"]).view.shownId.startsWith("a"));
    }

    // Gives up after a few broken photos; each update tries as many again.
    function test_onlyBrokenPhotosEnd() {
        const feed = createTemporaryObject(feeds, test);
        feed.list(["missing-one", "missing-two"]);
        const view = createTemporaryObject(views, test, {
            feed: feed, widgetId: run + "broken", sourceId: "recent"
        });
        tryCompare(feed, "photoError", Errors.ErrorKind.SERVER);
        wait(200);
        compare(feed.asked.length, 11);
        view.update();
        tryVerify(function() { return feed.asked.length === 22; });
        wait(200);
        compare(feed.asked.length, 22);
    }

    function test_archivedPhoto() {
        const s = start("archived", names("a"));
        const first = s.view.shownId;
        s.feed.archived = [first];
        s.view.update();
        tryVerify(function() { return s.view.shownId !== first; });
    }

    function test_dayOf_data() {
        return [
            { tag: "midnight", hour: 0, at: "2026-03-01T00:00:00", day: "2026-03-01" },
            { tag: "before reset", hour: 6, at: "2026-03-01T05:59:00", day: "2026-02-28" },
            { tag: "after reset", hour: 6, at: "2026-03-01T06:00:00", day: "2026-03-01" }
        ];
    }
    function test_dayOf(data) {
        compare(Store.dayOf(new Date(data.at), data.hour), data.day);
    }

    function test_emptyListClears() {
        const s = start("empty", ["a1"]);
        s.feed.list([]);
        compare(s.view.shownId, "");
    }

    // The last photo was archived, then another one came.
    function test_archivedDoesNotReturn() {
        const s = start("returns", ["a1"]);
        // Asked just now, so the next question is minutes away.
        s.view.update();
        s.feed.refreshSeconds = 300;
        s.feed.archived = ["a1"];
        s.feed.error = Errors.ErrorKind.EMPTY;
        s.feed.list([]);
        s.feed.error = Errors.ErrorKind.NONE;
        s.feed.list(["a2"]);
        tryCompare(s.view, "shownId", "a2");
    }

    // While the settings change or load the list is empty for a moment.
    function test_staysOverReload() {
        const s = start("reload", names("a"));
        const first = s.view.shownId;
        s.feed.list([]);
        s.feed.list(names("a"));
        tryCompare(s.view, "shownId", first);
    }

    function test_photoTellsWrongKey() {
        const s = start("key", ["a1"]);
        s.feed.key = "typo";
        s.view.sourceId = "album";
        s.feed.listSource = "album";
        s.feed.list(["a2"]);
        tryCompare(s.feed, "photoError", Errors.ErrorKind.KEY);
        s.feed.key = "key";
        s.view.update();
        tryCompare(s.view, "shownId", "a2");
        compare(s.feed.photoError, Errors.ErrorKind.NONE);
    }

    // Its album was away for a moment, and it was archived meanwhile.
    function test_archivedWhileAway() {
        const s = start("away", ["a1"]);
        // Asked just now, so the next question is minutes away.
        s.view.update();
        s.feed.refreshSeconds = 300;
        s.feed.error = Errors.ErrorKind.GONE;
        s.feed.list([]);
        s.feed.archived = ["a1"];
        s.feed.error = Errors.ErrorKind.NONE;
        s.feed.list(["a2"]);
        tryCompare(s.view, "shownId", "a2");
    }
}
