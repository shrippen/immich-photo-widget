import QtQuick
import QtTest
import "../../contents/ui"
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
        s.feed.list(names("b"));
        tryVerify(function() { return s.view.shownId.startsWith("b"); });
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
}
