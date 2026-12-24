import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API

// Photos of a pair leave the list: by state, which one, how, and whether the view is held.
//
//   MIDDLE  broad-0  tall-1  broad-2  tall-3  broad-4  broad-5        pair: tall-1 + tall-3
//   FRONT   tall-1   tall-3  broad-2  broad-4  broad-5
//   END     broad-0  broad-2 broad-4  tall-1   tall-3
TestCase {
    id: test
    when: windowShown
    width: 800
    height: 400
    visible: true

    readonly property string leftId: "tall-1"
    readonly property string rightId: "tall-3"
    // ids: the list. walk: what is seen from the start on, stepping `how`, before the pair comes.
    readonly property var layouts: [
        { ids: ["broad-0", leftId, "broad-2", rightId, "broad-4", "broad-5"], how: "advance",
          walk: ["broad-0"] },
        { ids: [leftId, rightId, "broad-2", "broad-4", "broad-5"], how: "goBack",
          walk: [leftId + "+" + rightId, "broad-5"] },
        { ids: ["broad-0", "broad-2", "broad-4", leftId, rightId], how: "advance",
          walk: ["broad-0", "broad-2", "broad-4"] }
    ]

    enum Layout { MIDDLE, FRONT, END }
    enum State { PAIR, LEFT_READ, RIGHT_READ, LARGE_LEFT, LARGE_RIGHT }

    Component {
        id: feeds
        // Holds the pictures of `holding` back until release(), those of `failing` do not come.
        FakeFeed {
            property var holding: []
            property var waiting: []
            property var failing: []

            function loadPhoto(id, callback) {
                if (failing.includes(id)) {
                    callback({ kind: Errors.ErrorKind.UNREACHABLE }, null);
                    return;
                }
                const load = function() { API.loadPhoto(server, key, id, callback); };
                if (holding.includes(id)) {
                    waiting = waiting.concat([load]);
                    return;
                }
                load();
            }

            function release() {
                holding = [];
                waiting.forEach(function(load) { load(); });
                waiting = [];
            }
        }
    }
    Component { id: views; SlideshowView { width: 640; height: 360; intervalSeconds: 3600 } }

    readonly property int fadeDuration: 1

    property var made: []

    function cleanup() {
        made.forEach(function(object) { object.destroy(); });
        made = [];
        wait(0);
    }

    function photos(ids) {
        return ids.map(function(id) {
            const shape = id.startsWith("tall") ? { width: 6, height: 12 } : { width: 12, height: 6 };
            return { id: id, shape: shape };
        });
    }

    function seen(view) {
        return [view.shownId, view.partnerId].filter(Boolean).join("+");
    }

    // Like tryVerify, but looks often: the tables are long.
    function until(isDone) {
        const end = Date.now() + 3000;
        while (!isDone() && Date.now() < end) {
            wait(1);
        }
    }

    function expect(view, expected, when) {
        until(function() { return seen(view) === expected; });
        compare(seen(view), expected, when);
    }

    // Images of the view that are read.
    function readCount(item) {
        const own = item.hasOwnProperty("isWhole") && item.status === Image.Ready ? 1 : 0;
        return Array.from(item.children).reduce(function(sum, c) { return sum + readCount(c); }, own);
    }

    // A view of these photos; its fades are short, the tables are long.
    function make(ids) {
        const feed = createTemporaryObject(feeds, test);
        feed.photos = photos(ids);
        const view = createTemporaryObject(views, test, { feed: feed });
        Array.from(view.children).find(function(c) { return c.hasOwnProperty("fadeDuration"); })
            .fadeDuration = fadeDuration;
        made = [view, feed];
        return { feed: feed, view: view };
    }

    function fader(view) {
        return Array.from(view.children).find(function(c) { return c.hasOwnProperty("fadeDuration"); });
    }

    // The photos the fade holds, loaded or on their way.
    function held(view) {
        return fader(view).loaded().concat(fader(view).coming());
    }

    function walk(view, expected, how) {
        expected.forEach(function(photo, at) {
            if (at > 0) {
                view[how]();
            }
            expect(view, photo, "walk");
        });
    }

    function enter(state, layout) {
        const place = layouts[layout];
        const made = make(place.ids);
        const feed = made.feed;
        const view = made.view;
        walk(view, place.walk, place.how);
        const before = place.walk[place.walk.length - 1];

        const isLoading = state === LeaveCase.State.LEFT_READ || state === LeaveCase.State.RIGHT_READ;
        if (isLoading) {
            // The photo before has faded in and what was below it has left the memory.
            until(function() { return view.isCovering && readCount(view) === 1; });
            feed.holding = [state === LeaveCase.State.LEFT_READ ? rightId : leftId];
            view.advance();
            until(function() { return readCount(view) === 2; });
            compare(seen(view), before);
            return { feed: feed, view: view };
        }

        view.advance();
        expect(view, leftId + "+" + rightId, "pair");
        if (state !== LeaveCase.State.PAIR) {
            view.isEnlarged = true;
            if (state === LeaveCase.State.LARGE_RIGHT) {
                view.showPhoto(rightId);
            }
            expect(view, state === LeaveCase.State.LARGE_RIGHT ? rightId : leftId, "large");
        }
        return { feed: feed, view: view };
    }

    function leave(feed, ids, how) {
        const rest = feed.photos.filter(function(p) { return !ids.includes(p.id); });
        if (how === "drop") {
            ids.forEach(function(id) { feed.drop(id); });
            return;
        }
        if (how === "hidden") {
            feed.hidden = ids;
        }
        feed.photos = rest;
    }

    // Rows: each way of leaving, running, paused and resting. rule(which, how, kept) tells what is
    // expected: [seen, after Next, after Back, then after closing: seen, after Next, after Back]
    // `kept` names what is merely unlisted but held: it is seen still, `which` is "none" then.
    function rows(state, rule, layout = LeaveCase.Layout.MIDDLE) {
        const found = [];
        ["left", "right", "both"].forEach(function(which) {
            ["list", "drop", "hidden"].forEach(function(how) {
                ["running", "paused", "resting"].forEach(function(mode) {
                    // Merely no longer listed, a held photo stays.
                    const isKept = how === "list" && mode !== "running";
                    const expected = rule(isKept ? "none" : which, how, isKept ? which : "");
                    const steps = expected.length > 3 ? ["next", "back", "close next", "close back"]
                                                      : ["next", "back"];
                    steps.forEach(function(then) {
                        found.push({ tag: [which, how, mode, then].join(", "), state: state, layout: layout, which: which,
                                     how: how, mode: mode, then: then, expected: expected });
                    });
                });
            });
        });
        return found;
    }

    function check(data) {
        const s = enter(data.state, data.layout);
        s.view.paused = data.mode === "paused";
        s.view.isResting = data.mode === "resting";
        const ids = { left: [leftId], right: [rightId], both: [leftId, rightId] }[data.which];
        leave(s.feed, ids, data.how);
        s.feed.release();

        const isClosing = data.then.startsWith("close");
        const isBack = data.then.endsWith("back");
        expect(s.view, data.expected[0], "left");
        const isKept = data.how === "list" && data.mode !== "running";
        compare(held(s.view).filter(function(id) { return !isKept && ids.includes(id); }), []);
        // Nothing comes late.
        wait(5);
        compare(seen(s.view), data.expected[0]);
        if (isClosing) {
            s.view.isEnlarged = false;
            expect(s.view, data.expected[3], "closed");
        }
        isBack ? s.view.goBack() : s.view.advance();
        const at = (isClosing ? 3 : 0) + (isBack ? 2 : 1);
        expect(s.view, data.expected[at], data.then);
    }
}
