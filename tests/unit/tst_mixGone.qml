import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/SourceMix.js" as Mix

// In a mix a list is only about fresh: whether a photo may still be shown is asked when its turn
// comes. And what is kept of a source stays small.
FeedServerCase {
    id: test
    name: "MixGone"
    when: windowShown
    width: 400
    height: 300
    visible: true

    Component { id: slideshows; SlideshowView { width: 200; height: 150; intervalSeconds: 3600 } }
    Component { id: faders; PhotoFader { width: 200; height: 150 } }
    // Answers as PhotoFeed does for a photo it has just taken out.
    Component {
        id: droppers
        QtObject {
            property var photos: ["left"]
            property string photoError: ""
            function askFaces(assetId, callback) {}
            function loadPhoto(assetId, callback) {
                callback({ kind: Errors.ErrorKind.GONE, isDropped: true }, "", "");
            }
        }
    }
    Component { id: dailies; DailyPhotoView { width: 200; height: 150 } }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    // tryVerify looks every 50 ms only, too slow for hundreds of turns.
    function soon(isDone, what = "", ms = 8000) {
        const end = Date.now() + ms;
        while (!isDone() && Date.now() < end) {
            wait(1);
        }
        verify(isDone(), what);
    }

    function ids(photos) {
        return photos.map(function(p) { return p.id; });
    }

    function names(name, from, count) {
        return Array.from({ length: count }, function(x, n) { return name + String(from + n).padStart(4, "0"); });
    }

    // The paths asked for so far.
    function requests() {
        return ask("requests");
    }

    // How often the record or the pictures of this photo were asked for since `before`.
    function asked(before, id) {
        return requests().slice(before).filter(function(path) {
            return path.split("?")[0].endsWith("/assets/" + id);
        }).length;
    }

    function watch(changes, props = {}) {
        const list = createTemporaryObject(feeds, test, Object.assign(
            { serverUrl: server, apiKey: "key", kind: "favorites album", ids: ["album:a"], count: 30,
              shuffle: false }, changes));
        const view = createTemporaryObject(slideshows, test, Object.assign({ feed: list }, props));
        const end = Date.now() + 8000;
        while (view.shownId === "" && Date.now() < end) {
            wait(1);
        }
        verify(view.shownId !== "");
        return { list: list, view: view };
    }

    function on(s) {
        const before = s.view.shownId;
        s.view.advance();
        soon(function() { return s.view.shownId !== before && s.view.shownId !== ""; },
             before + " " + s.list.photoError + " " + s.view.shownId + " " + s.list.photos.length + " " + s.list.loading + " " + ids(s.list.photos).slice(0,6) + " " + s.view._askedId + " " + s.view._place.index);
        return s.view.shownId;
    }

    // "Random" with a fixed number, also asked anew: the stock stays small.
    function test_stock_data() {
        return [{ tag: "never", every: 0 }, { tag: "once", every: 1000 }, { tag: "every 3rd", every: 3 },
                { tag: "every round", every: 1 }];
    }

    function test_stock(data) {
        change("many=3000&extra=a:200&dice=1");
        const open = Mix.open({ server: server, key: "key", kind: "random album", ids: ["album:a"], count: 30,
                                shuffle: false, hidden: [] });
        let most = 0;
        for (let round = 0; round < 100; round++) {
            if (data.every > 0 && (round === 5 || round % data.every === data.every - 1)) {
                Mix.renew(open);
            }
            const got = { done: false };
            Mix.nextBatch(open, function() { got.done = true; });
            soon(function() { return got.done; });
            wait(5);
            most = Math.max(most, open.parts.find(function(p) { return p.kind === "random"; }).stock.length);
        }
        verify(most <= 90, most);
    }

    // One of the album behind the archived ones. Which one: pages move where photos leave a list.
    function past(seen) {
        return Object.keys(seen).some(function(id) { return id.startsWith("a-") && id > "a-0319"; });
    }

    // A large album with photos archived after it was read: none of them comes on screen.
    function test_archived_data() {
        return [{ tag: "v2", version: "v2" }, { tag: "v4", version: "v4" }];
    }

    function test_archived(data) {
        change("extra=a:3000");
        const s = watch({ serverUrl: host + data.version });
        const gone = names("a-", 20, 300);
        change("extra=a:3000&archived=" + gone.join());
        const seen = {};
        // Past the last of them, the walk goes through the favorites and the album in turns.
        for (let turn = 0; turn < 400 && !past(seen); turn++) {
            s.view.feed.refresh();
            soon(function() { return !s.list.loading; });
            seen[on(s)] = true;
        }
        compare(gone.filter(function(id) { return seen[id]; }), []);
        verify(past(seen), Object.keys(seen).join());
        compare(s.list.photoError, Errors.ErrorKind.NONE);
    }

    // A large album asked anew all the time: each of its photos still comes, new ones with the
    // next pass at the latest, and its stock stays small (up to v2: the one answer).
    function test_passes_data() {
        return [{ tag: "v2", version: "v2", most: 3030 }, { tag: "v4", version: "v4", most: 1250 }];
    }

    function test_passes(data) {
        change("extra=a:3000");
        const open = Mix.open({ server: host + data.version, key: "key", kind: "favorites album",
                                ids: ["album:a"], count: 30, shuffle: false, hidden: [] });
        const seen = {};
        // Two passes of the album, twenty of it a round
        for (let round = 0; round < 310; round++) {
            if (round === 100) {
                change("extra=a:3030");
            }
            Mix.renew(open);
            const got = { list: null };
            Mix.nextBatch(open, function(err, photos) { got.list = photos || []; });
            soon(function() { return got.list !== null; });
            got.list.forEach(function(p) { seen[p.id] = true; });
            const held = open.parts.find(function(p) { return p.kind === "album"; }).stock.length;
            verify(held <= data.most, "round " + round + ": " + held);
        }
        compare(names("a-", 0, 3030).filter(function(id) { return !seen[id]; }), []);
    }

    // Hundreds in a row: one after the other, two requests each, and no failure is counted.
    function test_manyInARow() {
        change("extra=a:400");
        // Up to v2 the whole album is in the stock at once.
        const s = watch({ serverUrl: host + "v2", kind: "album themes", ids: ["album:a", "themes:=posed"],
                          useAll: true });
        const gone = names("a-", 1, 300);
        change("extra=a:400&archived=" + gone.concat(["tall-a", "broad-b", "turned-c"]).join());
        const before = requests().length;
        const first = s.view.shownId;
        s.view.advance();
        // Where a whole round is gone the area is empty until the next one that is there.
        soon(function() { return s.view.shownId !== first && s.view.shownId !== ""; },
             "still " + s.list.photos.length, 60000);
        compare(s.view.shownId, "a-0301");
        compare(s.list.photoError, Errors.ErrorKind.NONE);
        verify(asked(before, "a-0150") <= 2, asked(before, "a-0150"));
        verify(!ids(s.list.photos).includes("a-0150"));
    }

    // A clear no only: a refusal, a slow answer and a single source leave all as it was.
    function test_shownAnyway_data() {
        return [{ tag: "may not be read", more: "&forbidden=a-0000", props: {} },
                { tag: "too slow", more: "&archived=a-0000&slow_record=1", props: { checkWait: 1 } },
                { tag: "a single source", more: "&archived=a-0000",
                  props: { kind: "album", ids: ["a"] } }];
    }

    function test_shownAnyway(data) {
        change("extra=a:40");
        const list = createTemporaryObject(feeds, test, Object.assign(
            { serverUrl: server, apiKey: "key", kind: "favorites album", ids: ["album:a"], count: 30,
              shuffle: false }, data.props));
        soon(function() { return !list.loading && list.photos.length > 0; });
        change("extra=a:40" + data.more);
        const got = { err: undefined };
        const before = requests().length;
        list.loadPhoto("a-0000", function(err) { got.err = err; });
        soon(function() { return got.err !== undefined; });
        compare(got.err, null);
        verify(ids(list.photos).includes("a-0000"));
        compare(asked(before, "a-0000"), data.tag === "a single source" ? 0 : 1);
    }

    function test_gone_data() {
        return [{ tag: "archived", change: "archived" }, { tag: "locked", change: "locked" },
                { tag: "trashed", change: "trashed" }, { tag: "deleted", change: "deleted" }];
    }

    function test_gone(data) {
        change("extra=a:40");
        const list = createTemporaryObject(feeds, test, {
            serverUrl: server, apiKey: "key", kind: "favorites album", ids: ["album:a"], count: 30
        });
        soon(function() { return !list.loading && list.photos.length > 0; });
        change("extra=a:40&" + data.change + "=a-0001");
        // One answer, without a picture.
        const got = [];
        list.loadPhoto("a-0001", function(err, dataUri) { got.push([err && err.kind, dataUri]); });
        soon(function() { return got.length > 0; });
        wait(50);
        compare(got, [[Errors.ErrorKind.GONE, ""]]);
        verify(!ids(list.photos).includes("a-0001"));
    }

    // "Gone" after the time is up: the photo leaves all the same, and its load has one answer.
    function test_goneLate_data() {
        return [{ tag: "picture there", isEarly: true }, { tag: "picture to come", isEarly: false }];
    }

    function test_goneLate(data) {
        change("extra=a:40");
        const list = createTemporaryObject(feeds, test, {
            serverUrl: server, apiKey: "key", kind: "favorites album", ids: ["album:a"], count: 30, checkWait: 1
        });
        soon(function() { return !list.loading && list.photos.length > 0; });
        change("extra=a:40&archived=a-0001&slow_record=1");
        const got = [];
        const arrive = list._ifShown("a-0001", function(err, dataUri) { got.push(err ? err.kind : dataUri); });
        if (data.isEarly) {
            arrive(null, "picture");
        }
        soon(function() { return !ids(list.photos).includes("a-0001"); }, "still listed", 20000);
        if (!data.isEarly) {
            arrive(null, "picture");
        }
        wait(50);
        compare(got, [data.isEarly ? "picture" : Errors.ErrorKind.GONE]);
    }

    // What was last given is archived: the walk goes on behind the last one still there.
    function test_lastGivenGone_data() {
        return [{ tag: "five", gone: 5 }, { tag: "twenty", gone: 20 }];
    }

    function test_lastGivenGone(data) {
        change("extra=a:200");
        const open = Mix.open({ server: server, key: "key", kind: "favorites album", ids: ["album:a"],
                                count: 30, shuffle: false, hidden: [] });
        const next = function() {
            const got = { list: null };
            Mix.nextBatch(open, function(err, photos) { got.list = photos || []; });
            soon(function() { return got.list !== null; });
            return ids(got.list).filter(function(id) { return id.startsWith("a-"); });
        };
        compare(next(), names("a-", 0, 30));
        change("extra=a:200&archived=" + names("a-", 30 - data.gone, data.gone).join());
        Mix.renew(open);
        compare(next(), names("a-", 30, 30));
    }

    // The second of two portraits: the first stands alone.
    function test_partner() {
        change("extra=a:2");
        const list = createTemporaryObject(feeds, test, {
            serverUrl: server, apiKey: "key", kind: "album themes", ids: ["album:a", "themes:=posed"], count: 3
        });
        soon(function() { return !list.loading && list.photos.length > 0; });
        change("extra=a:2&archived=turned-c");
        const view = createTemporaryObject(slideshows, test, { feed: list, width: 640, height: 360 });
        for (let turn = 0; turn < 20; turn++) {
            soon(function() { return view.shownId !== "" && view.isCovering; });
            verify(view.shownId !== "turned-c" && view.partnerId !== "turned-c");
            view.advance();
            wait(20);
        }
        compare(list.photoError, Errors.ErrorKind.NONE);
    }

    // The photo of the day: another one is taken.
    function test_daily() {
        change("extra=a:2");
        const list = createTemporaryObject(feeds, test, {
            serverUrl: server, apiKey: "key", kind: "favorites album", ids: ["album:a"], count: 5
        });
        soon(function() { return !list.loading && list.photos.length > 0; });
        const all = ids(list.photos);
        const left = all[all.length - 1];
        change("extra=a:2&archived=" + all.filter(function(id) { return id !== left; }).join());
        const view = createTemporaryObject(dailies, test, {
            feed: list, widgetId: "gone-" + Date.now(), sourceId: list.chosenSource
        });
        soon(function() { return view.shownId !== ""; });
        compare(view.shownId, left);
    }

    // The kept photos without a server are shown as they are.
    function test_keptNotAsked() {
        change("extra=a:4");
        const s = watch({ widgetId: "kept-" + Date.now(), count: 5 });
        for (let turn = 0; turn < 6; turn++) {
            on(s);
        }
        const kept = s.list._keeper.photos().filter(function(p) { return p.id !== s.list._keeper.shownId; });
        verify(kept.length > 1, kept.length);
        verify(s.list._standIn.use());
        change("fail=503");
        const before = requests().length;
        const got = { done: false };
        s.list.loadPhoto(kept[0].id, function() { got.done = true; });
        soon(function() { return got.done; });
        compare(asked(before, kept[0].id), 0);
    }

    // The server says "gone" after the list has moved on: the slideshow waits for that photo in a
    // pause, and must still get another one.
    function test_goneTooLate_data() {
        return [{ tag: "kept photos stand in", isKept: true }, { tag: "not listed any more", isKept: false }];
    }

    function test_goneTooLate(data) {
        change("extra=a:40");
        const s = watch({ widgetId: "late-" + Date.now(), count: 5 });
        for (let turn = 0; turn < 4; turn++) {
            on(s);
            wait(20);
        }
        s.view.togglePause();
        const before = s.view.shownId;
        const listed = ids(s.list.photos);
        const next = listed[(listed.indexOf(before) + 1) % listed.length];
        change("extra=a:40&archived=" + next);
        const seen = [];
        s.view.shownIdChanged.connect(function() { seen.push(s.view.shownId); });
        // Asked for now, answered later
        s.view.advance();
        if (data.isKept) {
            // Nor is the server asked whether it is back: nothing else tells the view anything.
            s.list.isUnwatched = true;
            verify(s.list._standIn.use());
        } else {
            s.list._all = s.list._all.filter(function(p) { return p.id !== next; });
        }
        soon(function() { return seen.length > 0; }, "still " + s.view.shownId);
        wait(200);
        compare(seen.length, 1, seen.join());
        verify(seen[0] !== next && seen[0] !== "", seen.join());
        compare(s.list.photoError, Errors.ErrorKind.NONE);
    }

    function test_takenOutNoFailure() {
        const fader = createTemporaryObject(faders, test, { feed: createTemporaryObject(droppers, test) });
        let skipped = 0;
        let isGivenUp = false;
        fader.skipped.connect(function() { skipped++; });
        fader.gaveUp.connect(function() { isGivenUp = true; });
        for (let n = 0; n <= fader.maxSkips + 1; n++) {
            fader.show("taken-" + n);
        }
        verify(!isGivenUp);
        compare(skipped, fader.maxSkips + 2);
    }

    function ago(years) {
        const date = new Date();
        date.setFullYear(date.getFullYear() - years);
        date.setDate(date.getDate() - 1);
        return Qt.formatDate(date, "yyyy-MM-dd");
    }

    // Random walks through the widget: seasons, periods, "shuffle" and refreshes, with photos
    // archived on the way. None of those comes on screen.
    function test_walk_data() {
        const rows = [];
        for (let seed = 1; seed <= 6; seed++) {
            rows.push({ tag: String(seed), seed: seed });
        }
        return rows;
    }

    function test_walk(data) {
        let state = data.seed;
        const roll = function(sides) {
            state = (Math.imul(state, 1664525) + 1013904223) | 0;
            return (state >>> 8) % sides;
        };
        const size = roll(4) === 0 ? 300 + roll(1200) : 20 + roll(60);
        const years = 1 + roll(12);
        const taken = names("a-", 0, size).concat(names("favorite-", 0, 600)).map(function(id) {
            return id + ":" + ago(parseInt(id.slice(-4), 10) % years);
        }).join();
        const gone = [];
        const changes = function() {
            return "extra=a:" + size + "&dice=1&taken=" + taken
                + (gone.length > 0 ? "&archived=" + gone.join() : "");
        };
        change(changes());
        const count = [7, 30][roll(2)];
        const s = watch({ serverUrl: host + ["v2", "v4"][roll(2)], count: count, useAll: roll(3) === 0,
                          kind: ["favorites album", "album random"][roll(2)], shuffle: roll(2) === 1,
                          inSeason: roll(2) === 1, period: ["all", "all", "year", "fiveYears"][roll(4)] });
        const every = [1, 3, 17, 1000][roll(4)];
        const fader = Array.from(s.view.children).find(function(c) { return c.coming !== undefined; });
        for (let step = 0; step < 80; step++) {
            // Some at once, not one on screen: those are asked about at a refresh.
            if (roll(6) === 0) {
                const listed = ids(s.list.photos).filter(function(id) {
                    return id !== s.view.shownId && id !== s.view.partnerId;
                });
                for (let n = roll(8); n >= 0 && listed.length > 6; n--) {
                    gone.push(listed.splice(roll(listed.length), 1)[0]);
                }
                change(changes());
            }
            if (step % every === every - 1) {
                s.list.refresh();
                soon(function() { return !s.list.loading; });
            }
            // Where all the others are gone, the one on screen stays.
            if (!s.view.canBrowse) {
                continue;
            }
            const before = s.view.shownId;
            if (roll(8) === 0) {
                s.view.goBack();
            } else {
                s.view.advance();
            }
            // Where the others of the list all turn out gone, a turn ends on this photo, and the next
            // one goes on. A photo still on its way ignores that, so a view which stands fails.
            let turned = Date.now();
            soon(function() {
                if (s.view.shownId !== before && s.view.shownId !== "") {
                    return true;
                }
                // Meanwhile all the others have turned out gone.
                if (!s.view.canBrowse && !s.list.loading && !fader.busy) {
                    return true;
                }
                if (Date.now() - turned > 1000) {
                    turned = Date.now();
                    s.view.advance();
                }
                return false;
            }, "step " + step + " " + before + " " + s.list.photoError + " " + s.list.photos.length, 20000);
            const seen = [s.view.shownId, s.view.partnerId];
            verify(seen.every(function(id) { return gone.indexOf(id) < 0; }), "step " + step + ": " + seen);
            compare(s.list.photoError, Errors.ErrorKind.NONE);
        }
    }
}
