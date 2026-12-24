import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors

// The same photo lost a second time, against tests/fake_immich.py.
FeedCase {
    id: test
    name: "RunOutAgain"
    when: windowShown
    width: 400
    height: 300
    visible: true

    Component { id: feeds; PhotoFeed {} }
    Component { id: slides; SlideshowView { width: 100; height: 100; intervalSeconds: 3600 } }
    Component { id: dailies; DailyPhotoView { width: 100; height: 100 } }

    property int widgets: 0

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        const args = Array.from(arguments).slice(2);
        return (count === 1 ? one : many).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    // Timers far off: every turn is made by hand.
    function makeFeed(settings) {
        return createTemporaryObject(feeds, test, Object.assign({
            serverUrl: server, apiKey: "key", refreshSeconds: 3600, firstRetry: 100000
        }, settings));
    }

    function ids(feed) {
        return feed.photos.map(function(p) { return p.id; });
    }

    // No list on its way, also not one that follows from the last.
    function quiet(feed) {
        do {
            until(function() { return !feed.loading; });
            wait(30);
        } while (feed.loading);
    }

    // The requests for a list since `before`, a length of requests().
    function asked(before) {
        return requests().slice(before).filter(function(p) {
            return p.includes("/search/") || p.includes("/memories?") || p.includes("/albums/");
        }).length;
    }

    // The timer that runs: the next try after a failure, else the next look for new photos.
    function turn(feed) {
        if (isWaiting(feed)) {
            retryNow(feed);
        } else {
            refreshNow(feed);
        }
        quiet(feed);
    }

    function shows(view, id) {
        tryVerify(function() { return view.shownId === id && !view.busy; });
    }

    function start(data) {
        change("x=" + data.changes);
        const isDaily = data.view === "daily";
        const feed = makeFeed(Object.assign({ keepsPlace: !isDaily }, data.settings));
        const view = createTemporaryObject(isDaily ? dailies : slides, test, isDaily ? {
            feed: feed, widgetId: "again-" + Date.now() + "-" + ++widgets, sourceId: feed.chosenSource
        } : { feed: feed });
        until(function() { return view.shownId !== "" && view.isCovering; });
        return { feed: feed, view: view };
    }

    // What the view does at its next turn.
    function check(s) {
        if (s.view._checkShown) {
            s.view._checkShown();
            return;
        }
        s.view._checkedAt = 0;
        s.view.update();
    }

    function sources() {
        return [
            { tag: "memories", settings: { kind: "memories" }, changes: "&memories=daughters" },
            { tag: "newest", settings: { kind: "recent", count: 1 }, changes: "" },
            { tag: "album", settings: { kind: "album", ids: ["shared"], count: 1 }, changes: "" }
        ];
    }

    function inViews(list) {
        const rows = [];
        list.forEach(function(row) {
            rows.push(Object.assign({}, row, { tag: row.tag + ", slideshow", view: "slideshow" }));
            rows.push(Object.assign({}, row, { tag: row.tag + ", one a day", view: "daily" }));
        });
        return rows;
    }

    // Case A: hidden, shown again, hidden again.
    function test_hiddenAgain_data() {
        return inViews(sources());
    }
    function test_hiddenAgain(data) {
        const s = start(data);
        const first = s.view.shownId;
        for (let i = 0; i < 3; i++) {
            s.feed.hidden = [first];
            wait(1);
            quiet(s.feed);
            s.feed.hidden = [];
            turn(s.feed);
            tryVerify(function() { return ids(s.feed).includes(first); });

            const before = requests().length;
            s.feed.hidden = [first];
            wait(1);
            quiet(s.feed);
            verify(asked(before) > 0 || s.feed.photos.length > 0, "round " + i + ": nothing asked");
            // One photo of the newest or of an album, hidden: the list holds no other.
            if (data.settings.kind === "memories") {
                verify(s.feed.photos.length > 0, "round " + i + ": nothing to show");
            }
            s.feed.hidden = [];
            turn(s.feed);
        }
    }

    // Case B and C: after hiding and showing again, or after a restore, it is archived.
    function test_archivedAgain_data() {
        const rows = [];
        inViews(sources()).forEach(function(row) {
            rows.push(Object.assign({}, row, { tag: row.tag + ", hidden before", isHidden: true }));
            rows.push(Object.assign({}, row, { tag: row.tag + ", restored before", isHidden: false }));
        });
        return rows;
    }
    function test_archivedAgain(data) {
        const s = start(data);
        const first = s.view.shownId;
        for (let i = 0; i < 3; i++) {
            if (data.isHidden) {
                s.feed.hidden = [first];
                wait(1);
                quiet(s.feed);
                s.feed.hidden = [];
            }
            change("x=" + data.changes);
            turn(s.feed);
            // The photo of the day is another one by now; the list is what counts.
            tryVerify(function() { return ids(s.feed).includes(first); });
            if (data.view === "daily") {
                s.view.showPhoto(first);
            } else if (s.view.shownId !== first) {
                // The album lists two.
                s.view.advance();
            }
            shows(s.view, first);

            change("archived=" + first + data.changes);
            check(s);
            tryVerify(function() { return s.view.shownId !== "" && s.view.shownId !== first; });
        }
    }

    // A server that names two photos it no longer shows, each in turn: at most one question for
    // each between two looks for new photos.
    function test_stillNamedInTurn() {
        const feed = makeFeed({ kind: "album", ids: ["shared"] });
        quiet(feed);
        const perList = (function() {
            const before = requests().length;
            refreshNow(feed);
            quiet(feed);
            return asked(before);
        })();
        const named = feed.photos.length;

        for (let round = 0; round < 10; round++) {
            const before = requests().length;
            for (let i = 0; i < 3 * named && feed.photos.length > 0; i++) {
                feed.drop(ids(feed)[0]);
                quiet(feed);
            }
            verify(asked(before) <= named * perList, "round " + round + ": " + asked(before));
            turn(feed);
            verify(feed.photos.length > 0, "round " + round);
        }
    }

    // --------------------------------------------------------------------------
    // Anything in any order, from a fixed start
    // --------------------------------------------------------------------------

    property int seed: 1

    function random(below) {
        seed = (seed * 48271) % 2147483647;
        return seed % below;
    }

    function pick(list) {
        return list[random(list.length)];
    }

    function without(list, gone) {
        return list.filter(function(id) { return !gone.includes(id); });
    }

    // What the server's list holds that may be shown; `all` is its order with nothing changed.
    function showable(world, data) {
        const isRemembered = data.settings.kind === "memories";
        const found = isRemembered ? without(without(["own", "daughters"], world.archived), world.hidden) : [];
        if (found.length > 0) {
            return found;
        }
        const listed = without(world.all, world.archived);
        return without(data.settings.useAll ? listed : listed.slice(0, data.settings.count), world.hidden);
    }

    function tell(world, data) {
        change("archived=" + world.archived.join() + (world.isAway ? "&fail=503" : "")
               + (data.settings.kind === "memories" ? "&memories=own,daughters" : ""));
    }

    // As the views do: the photo on screen is checked, and dropped when the server says so.
    function look(feed, world) {
        for (let i = 0; i < 8; i++) {
            if (world.isAway || feed.photos.length === 0 || !world.archived.includes(ids(feed)[0])) {
                return;
            }
            feed.drop(ids(feed)[0]);
            quiet(feed);
        }
    }

    function step(world, feed, data) {
        const shown = ids(feed);
        switch (random(8)) {
        case 0:
            if (shown.length > 0) {
                world.hidden = world.hidden.concat([pick(shown)]);
            }
            break;
        case 1:
            if (world.hidden.length > 0) {
                const back = pick(world.hidden);
                world.hidden = without(world.hidden, [back]);
                world.lost = without(world.lost, [back]);
            }
            break;
        case 2:
            world.lost = without(world.lost, world.hidden);
            world.hidden = [];
            break;
        case 3:
            if (shown.length > 0) {
                world.archived = world.archived.concat([pick(shown)]);
                tell(world, data);
            }
            return "archive";
        case 4:
            world.archived = random(2) === 0 ? [] : world.archived.slice(1);
            tell(world, data);
            return "restore";
        case 5:
            return "turn";
        case 6:
            world.isAway = true;
            tell(world, data);
            return "away";
        default:
            world.isAway = false;
            tell(world, data);
            return "back";
        }
        feed.hidden = world.hidden;
        return "hidden";
    }

    function test_anyOrder_data() {
        const rows = [];
        let start = 7;
        ["recent", "memories"].forEach(function(kind) {
            [1, 30].forEach(function(count) {
                [["", false, false], [", all", true, false], [", mixed", false, true], [", all mixed", true, true]]
                    .forEach(function(mode) {
                        rows.push({
                            tag: kind + " " + count + mode[0], start: start++,
                            settings: { kind: kind, count: count, useAll: mode[1], shuffle: mode[2] }
                        });
                    });
            });
        });
        return rows;
    }
    function test_anyOrder(data) {
        change("x=");
        const whole = makeFeed({ kind: "recent", useAll: true });
        quiet(whole);
        const world = { all: ids(whole), archived: [], hidden: [], isAway: false, lost: [] };
        whole.destroy();
        tell(world, data);
        seed = data.start;

        const feed = makeFeed(data.settings);
        quiet(feed);
        const trail = [];
        for (let i = 0; i < 40; i++) {
            const before = ids(feed);
            const count = requests().length;
            // A next try that waits already: no question beside it.
            const hadTry = isWaiting(feed);
            const done = step(world, feed, data);
            wait(1);
            if (done === "turn") {
                world.lost = [];
                turn(feed);
            }
            quiet(feed);
            look(feed, world);
            trail.push(done + " a=" + world.archived + " h=" + world.hidden + " -> " + ids(feed));
            const said = trail.slice(-6).join(" | ");
            verify(asked(count) <= 12, said);

            // Lost just now: asked at once, unless each of these was lost since the last turn.
            const isLoss = before.length > 0 && feed.photos.length === 0;
            const isNew = isLoss && before.some(function(id) { return !world.lost.includes(id); });
            if (isLoss) {
                world.lost = world.lost.concat(before);
            }
            if (world.isAway || showable(world, data).length === 0) {
                continue;
            }
            if (isNew && !hadTry) {
                verify(feed.photos.length > 0, "not asked at once: " + said);
            }
            // At the latest the next turn brings one.
            if (feed.photos.length === 0) {
                world.lost = [];
                turn(feed);
                look(feed, world);
                verify(feed.photos.length > 0, "nothing after a turn: " + said);
            }
        }
    }
}
