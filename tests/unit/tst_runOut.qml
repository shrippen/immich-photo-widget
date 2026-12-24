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
              changes: "", id: "other-album" }
        ];
    }
    function test_onlyPhoto(data) {
        const start = requests().length;
        const s = daily(data.settings);
        compare(s.view.shownId, data.id);
        // What one question for this list takes.
        const perList = asked(start).length;
        const before = requests().length;

        change("archived=" + data.id);
        check(s);
        until(function() { return s.feed.error === Errors.ErrorKind.EMPTY; });
        wait(300);
        const questions = asked(before).length;
        compare(s.view.shownId, "");

        change("x=");
        retryNow(s.feed);
        tryVerify(function() { return s.view.shownId === data.id; });
        compare(questions, perList);
    }

    // A server that goes on naming what it no longer shows: asked once, not without end.
    function test_stillNamed() {
        const start = requests().length;
        const s = daily({ kind: "album", ids: ["second"] });
        const perList = asked(start).length;
        const before = requests().length;

        s.feed.drop("other-album");
        until(function() { return s.feed.photos.length === 1 && !s.feed.loading; });
        s.feed.drop("other-album");
        wait(300);

        compare(asked(before).length, perList);
        compare(s.feed.error, Errors.ErrorKind.EMPTY);
    }
}
