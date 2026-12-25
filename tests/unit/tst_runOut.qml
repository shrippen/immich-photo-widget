import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors

// The loaded list runs out while the source may hold more, against tests/fake_immich.py.
FeedCase {
    id: test
    name: "RunOut"
    when: windowShown
    width: 400
    height: 300
    visible: true

    Component { id: feeds; PhotoFeed {} }
    Component { id: views; DailyPhotoView { width: 100; height: 100 } }

    property int widgets: 0

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        const args = Array.from(arguments).slice(2);
        return (count === 1 ? one : many).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    // The photo of the day of a widget that loads one photo at a time.
    function daily(settings) {
        const feed = createTemporaryObject(feeds, test, Object.assign({
            serverUrl: server, apiKey: "key", count: 1, keepsPlace: false
        }, settings));
        const view = createTemporaryObject(views, test, {
            feed: feed, widgetId: "run-out-" + Date.now() + "-" + ++widgets, sourceId: feed.chosenSource
        });
        until(function() { return view.shownId !== "" && view.isCovering; });
        return { feed: feed, view: view };
    }

    // The requests for a list since `before`, a length of requests().
    function asked(before) {
        return requests().slice(before).filter(function(p) {
            return p.includes("/search/") || p.includes("/memories?") || p.includes("/albums/");
        });
    }

    // As the timer does, without waiting for its turn.
    function check(s) {
        s.view._checkedAt = 0;
        s.view.update();
    }

    function test_oneAtATime_data() {
        return [
            { tag: "newest", settings: { kind: "recent" }, changes: "" },
            { tag: "favorites", settings: { kind: "favorites" }, changes: "" },
            { tag: "album", settings: { kind: "album", ids: ["shared"] }, changes: "" },
            { tag: "one memory", settings: { kind: "memories" }, changes: "&memories=daughters" },
            { tag: "no memory", settings: { kind: "memories" }, changes: "&memories=none" }
        ];
    }
    function test_oneAtATime(data) {
        change("x=" + data.changes);
        const s = daily(data.settings);
        const first = s.view.shownId;

        change("archived=" + first + data.changes);
        check(s);
        tryVerify(function() { return s.view.shownId !== "" && s.view.shownId !== first; });
        compare(s.feed.error, Errors.ErrorKind.NONE);
    }

    // The source holds this one photo only: asked once, then "empty"; restored, it comes back.
    function test_onlyPhoto_data() {
        return [
            { tag: "album", settings: { kind: "album", ids: ["second"] }, changes: "", id: "other-album" },
            { tag: "all of it", settings: { kind: "album", ids: ["second"], useAll: true, shuffle: true },
              changes: "", id: "other-album" },
            // In a mix: no source has anything left to show.
            { tag: "mix", settings: { kind: "album memories", ids: ["album:second"] },
              changes: "&memories=none", id: "other-album" }
        ];
    }
    function test_onlyPhoto(data) {
        change("x=" + data.changes);
        const start = requests().length;
        const s = daily(data.settings);
        compare(s.view.shownId, data.id);
        // What one question for this list takes.
        const perList = asked(start).length;
        const before = requests().length;

        change("archived=" + data.id + data.changes);
        check(s);
        until(function() { return s.feed.error === Errors.ErrorKind.EMPTY; });
        wait(300);
        const questions = asked(before).length;
        compare(s.view.shownId, "");

        change("x=" + data.changes);
        retryNow(s.feed);
        tryVerify(function() { return s.view.shownId === data.id; });
        compare(questions, perList);
    }

    // A server that goes on naming what it no longer shows: asked once, not without end.
    function test_stillNamed_data() {
        return [
            { tag: "album", settings: { kind: "album", ids: ["second"] }, changes: "" },
            { tag: "mix", settings: { kind: "album memories", ids: ["album:second"] }, changes: "&memories=none" }
        ];
    }
    function test_stillNamed(data) {
        change("x=" + data.changes);
        const start = requests().length;
        const s = daily(data.settings);
        const perList = asked(start).length;
        const before = requests().length;

        s.feed.drop("other-album");
        until(function() { return s.feed.photos.length === 1 && !s.feed.loading; });
        s.feed.drop("other-album");
        wait(300);

        compare(asked(before).length, perList);
        compare(s.feed.error, Errors.ErrorKind.EMPTY);
    }

    // The slideshow of a mix: all of it archived between two looks is "empty", after one question.
    function test_mixRunsOut_data() {
        return [{ tag: "at a photo found gone", isRefreshed: false },
                { tag: "at a refresh", isRefreshed: true }];
    }
    function test_mixRunsOut(data) {
        change("memories=none");
        const feed = createTemporaryObject(feeds, test, {
            serverUrl: server, apiKey: "key", kind: "album memories", ids: ["album:second"]
        });
        until(function() { return feed.photos.length === 1 && !feed.loading; });
        const before = requests().length;

        change("archived=other-album&memories=none");
        if (data.isRefreshed) {
            refreshNow(feed);
            feed.reachedEnd();
        } else {
            feed.drop("other-album");
        }
        until(function() { return feed.error === Errors.ErrorKind.EMPTY && !feed.loading; });
        wait(300);
        // One question: the memories, the album and its search
        compare(asked(before).length, 3);

        change("memories=none");
        retryNow(feed);
        until(function() { return feed.photos.length === 1 && feed.error === Errors.ErrorKind.NONE; });
    }

    // Every photo of a mix hidden: said so, and asked no further.
    function test_mixHidden() {
        change("memories=none");
        const feed = createTemporaryObject(feeds, test, {
            serverUrl: server, apiKey: "key", kind: "album memories", ids: ["album:second"]
        });
        until(function() { return feed.photos.length === 1 && !feed.loading; });
        const before = requests().length;
        feed.hidden = ["other-album"];
        wait(500);
        verify(asked(before).length <= 3, asked(before).join());
        compare(feed.photos.length, 0);
        compare(feed.loading, false);
    }
}
