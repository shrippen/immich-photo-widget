import QtQuick

// Anything in any order, from a fixed start: after each step the fade holds no photo that had to
// go. Only the old picture may stand alone until the next one is there; a removed or hidden photo
// is never seen. Pictures come slowly or not at all now and then.
LeaveCase {
    name: "PairsLeaveRandom"

    readonly property var pool: ["tall-1", "tall-2", "broad-3", "tall-4", "broad-5", "tall-6",
                                 "tall-7", "broad-8"]
    readonly property int steps: 700

    property int state: 0

    // The same numbers on every run.
    function random(count) {
        state = (state * 75 + 74) % 65537;
        return state % count;
    }

    function pick(list) {
        return list[random(list.length)];
    }

    // Some of the pool that may still be listed, at least two, in another order now and then.
    function newList(dropped, hidden) {
        const rest = pool.filter(function(id) { return !dropped.includes(id) && !hidden.includes(id); });
        const list = rest.filter(function() { return random(4) > 0; });
        if (random(3) === 0 && list.length > 1) {
            list.push(list.shift());
        }
        return list.length > 1 ? list : rest;
    }

    // The things a step may do to this view, and what had to go by the steps so far.
    function actionsFor(feed, view) {
        const gone = { dropped: [], hidden: [], banned: [] };

        // What has to go after a change of the list.
        const judge = function() {
            const listed = feed.photos.map(function(p) { return p.id; });
            const isHeld = view.paused || view.isResting;
            gone.banned = pool.filter(function(id) {
                if (gone.dropped.includes(id) || gone.hidden.includes(id)) {
                    return true;
                }
                return !listed.includes(id) && (!isHeld || gone.banned.includes(id));
            });
        };

        const actions = {
            next: function() { view.advance(); },
            back: function() { view.goBack(); },
            large: function() { view.isEnlarged = !view.isEnlarged; },
            popup: function() { view.isAreaSeen = !view.isAreaSeen; },
            pause: function() { view.paused = !view.paused; },
            rest: function() { view.isResting = !view.isResting; },
            slow: function() {
                if (feed.holding.length > 0) {
                    feed.release();
                    return;
                }
                feed.holding = pool.filter(function() { return random(2) === 0; });
            },
            fail: function() {
                feed.failing = feed.failing.length > 0 ? [] : pool.filter(function() { return random(3) > 0; });
            },
            // The server does not show it any more; the view finds out by asking.
            archive: function() {
                const id = view.shownId;
                if (gone.dropped.length >= 3 || id === "") {
                    return;
                }
                feed.archived = [id];
                const isFound = function() { gone.dropped = gone.dropped.concat([id]); judge(); };
                feed.dropped.connect(isFound);
                feed.refreshed();
                feed.dropped.disconnect(isFound);
                feed.archived = [];
            },
            jump: function() {
                const other = view.partnerId || pick(feed.photos).id;
                view.showPhoto(other);
            },
            list: function() {
                feed.photos = photos(newList(gone.dropped, gone.hidden));
                judge();
            },
            drop: function() {
                if (gone.dropped.length >= 3) {
                    gone.dropped = [];
                    return;
                }
                const id = random(2) && view.shownId || pick(feed.photos).id;
                gone.dropped = gone.dropped.concat([id]);
                feed.drop(id);
                judge();
            },
            hide: function() {
                gone.hidden = gone.hidden.length < 2
                    ? gone.hidden.concat([random(2) && view.shownId || pick(pool)]) : [];
                feed.hidden = gone.hidden;
                feed.photos = photos(newList(gone.dropped, gone.hidden));
                judge();
            }
        };

        return { actions: actions, gone: gone };
    }

    function test_anyOrder_data() {
        return [1, 2, 3].map(function(start) { return { tag: "start " + start, start: start }; });
    }

    function test_anyOrder(data) {
        state = data.start;
        const made = make(pool);
        const feed = made.feed;
        const view = made.view;
        const done = [];

        const walk = actionsFor(feed, view);
        const actions = walk.actions;
        const names = Object.keys(actions).concat(["next", "large", "large", "list"]);

        for (let step = 0; step < steps; step++) {
            const name = pick(names);
            const wasEmpty = feed.photos.length === 0;
            done.push(name);
            if (!wasEmpty || name === "list") {
                actions[name]();
            }
            // Sometimes the next step finds the photos still on their way.
            wait([0, 0, 2, 10][random(4)]);

            const log = "step " + step + " (" + done.slice(-8).join(" ") + "): ";
            const isAlone = view.partnerId === "";
            compare(held(view).filter(function(id) {
                return walk.gone.banned.includes(id) && !(isAlone && id === view.shownId);
            }), [], log + "held");
            verify(!walk.gone.banned.includes(view.partnerId), log + "beside: " + view.partnerId);
            verify(!walk.gone.banned.includes(view.shownId) || view.partnerId === "", log + "paired: " + seen(view));
            const out = walk.gone.dropped.concat(walk.gone.hidden);
            verify(!out.includes(view.shownId) && !out.includes(view.partnerId), log + "seen: " + seen(view));
        }
    }
}
