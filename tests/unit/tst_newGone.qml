import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors

// A new photo which is archived or deleted, and "Undo" after hiding one in between.
NewCase {
    id: test
    name: "NewGone"
    when: windowShown
    width: 400
    height: 300
    visible: true

    // With a period the new one is not in the list: archived, it leaves the screen at the refresh.
    function test_newArchived_data() {
        return [{ tag: "v2", version: "v2" }, { tag: "v4", version: "v4" }];
    }

    function test_newArchived(data) {
        const taken = Array.from({ length: 40 }, function(x, n) { return name(n) + ":" + ago(5); });
        const base = "extra=shared:40&taken=" + taken.join() + ",own:" + ago(5) + ",daughters:2001-01-01"
                     + "&uploaded=daughters:" + ago(1);
        change(base);
        const list = loaded(album({ useAll: true, shuffle: false, period: "year" }, data.version));
        const view = createTemporaryObject(slideshows, test, { feed: list });
        until(function() { return view.shownId !== ""; });
        for (let n = 0; view.shownId !== "daughters"; n++) {
            verify(n < 100);
            on(view);
        }
        change(base + "&archived=daughters");
        list.refresh();
        until(function() { return !list.loading; });
        until(function() { return view.shownId !== "daughters" && view.shownId !== ""; });
    }

    // Archived or deleted since it was last listed, a new one never comes in between.
    function test_goneBetween_data() {
        const rows = [];
        const sources = [{ tag: "alone", more: {} }, { tag: "period", more: { period: "year" } },
                         { tag: "mix", more: { kind: "favorites album", ids: ["album:shared"], useAll: false,
                                               count: 30 } }];
        for (const source of sources) {
            for (const what of ["archived", "deleted"]) {
                rows.push({ tag: what + " " + source.tag, more: source.more, what: what });
            }
        }
        return rows;
    }

    function test_goneBetween(data) {
        // Taken this year, so that a period lists them
        const taken = "&taken=" + Array.from({ length: 62 }, function(x, n) { return name(n) + ":" + ago(5); }).join();
        change(news(62, [45]) + taken);
        const list = loaded(feed(Object.assign(
            { kind: "album", ids: ["shared"], useAll: true, shuffle: false }, data.more)));
        const view = createTemporaryObject(slideshows, test, { feed: list });
        until(function() { return view.shownId !== ""; });
        change(news(62, [45]) + taken + "&" + data.what + "=" + name(45));
        for (let n = 0; n < 16; n++) {
            verify(on(view) !== name(45), n);
        }
        compare(view.feed.photoError, Errors.ErrorKind.NONE);
    }

    // "Undo" goes on where the walk stood, whatever happened in between.
    function test_undoLate_data() {
        return [{ tag: "hidden while the next one loads", how: "loading" },
                { tag: "another one left since", how: "left" },
                { tag: "undone before the next one is there", how: "early" }];
    }

    function test_undoLate(data) {
        const view = watch(62, [45]);
        compare(on(view), name(45));
        const next = follower(view, view._place.id);
        const hide = function() { view.feed.hidden = [name(45)]; };
        const undo = function() {
            view.feed.hidden = [];
            view.bringBack(name(45));
        };
        if (data.how === "loading") {
            view.advance();
            compare(view.shownId, name(45));
            hide();
            until(function() { return view.shownId !== name(45) && view.shownId !== ""; });
        } else if (data.how === "left") {
            turn(view, hide);
            view.togglePause();
            turn(view, function() { view.feed.drop(view.shownId); });
        } else {
            hide();
        }
        // Behind the one seen since; with none seen, the one that was to follow.
        const expected = data.how === "early" ? next : follower(view, view.shownId);
        turn(view, undo);
        compare(view.shownId, name(45));
        compare(on(view), expected);
    }
}
