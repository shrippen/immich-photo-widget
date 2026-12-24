import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/DailyStore.js" as Store
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/SourceMix.js" as Mix

// What came new into a chosen shared album: now and then in between, with a sticker.
FeedServerCase {
    id: test
    name: "NewPhotos"
    when: windowShown
    width: 400
    height: 300
    visible: true

    readonly property string june: Qt.locale().standaloneMonthName(5) + " 2019"

    Component { id: newsOf; NewPhotos {} }
    Component { id: views; DailyPhotoView { width: 100; height: 100 } }
    Component { id: slideshows; SlideshowView { width: 200; height: 150; intervalSeconds: 3600 } }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    Component { id: captions; PhotoCaption { width: 400 } }

    // e.g. "2026-12-23", this many days before today
    function ago(days) {
        const date = new Date();
        date.setDate(date.getDate() - days);
        return Qt.formatDate(date, "yyyy-MM-dd");
    }

    function album(changes, version = "v4") {
        return feed(Object.assign({ serverUrl: host + version, kind: "album", ids: ["shared"] }, changes));
    }

    function loaded(list) {
        tryVerify(function() { return !list.loading && (list.photos.length > 0 || list.error !== ""); });
        return list;
    }

    function ids(list) {
        return list.photos.map(function(p) { return p.id; });
    }

    // The searches for new photos since `before`
    function lookups(before) {
        return searches().slice(before).filter(function(s) { return s[1].createdAfter !== undefined; });
    }

    // Looks the photo up, as the view does for the one on screen.
    function isNew(list, id) {
        list.askAbout(id);
        tryVerify(function() { return list.info(id) !== null; });
        return list.info(id).isNew === true;
    }

    // An album that is not shared: nothing asked, nothing marked.
    function test_notShared() {
        change("uploaded=other-album:" + ago(1));
        const before = searched();
        const list = loaded(album({ ids: ["second"] }));
        compare(ids(list), ["other-album"]);
        compare(lookups(before), []);
        verify(!isNew(list, "other-album"));
    }

    function test_otherSources() {
        change("uploaded=own:" + ago(1));
        const before = searched();
        const list = loaded(feed({ kind: "recent" }));
        compare(lookups(before), []);
        verify(!isNew(list, "own"));
    }

    function test_versions_data() {
        // Up to v2 the album itself lists its photos: nothing more to ask.
        return [{ tag: "v2", version: "v2", asks: 0 }, { tag: "v3", version: "v3", asks: 1 },
                { tag: "v4", version: "v4", asks: 1 }];
    }

    function test_versions(data) {
        change("uploaded=daughters:" + ago(1) + ",own:" + ago(8));
        const before = searched();
        const list = loaded(album({}, data.version));
        compare(lookups(before).length, data.asks);
        verify(isNew(list, "daughters"));
        compare(list.info("daughters").album, "shared");
        verify(!isNew(list, "own"));
        compare(ids(list).filter(function(id) { return id === "daughters"; }).length, 1);
        compare(list.newOnes(), ["daughters"]);
    }

    // An old photo that came today counts, also outside the period.
    function test_period_data() {
        return [{ tag: "v2", version: "v2" }, { tag: "v4", version: "v4" }];
    }

    function test_period(data) {
        change("uploaded=daughters:" + ago(0) + "&taken=daughters:2001-01-01,own:" + ago(5));
        const list = loaded(album({ period: "year" }, data.version));
        compare(ids(list), ["own"]);
        compare(list.newOnes(), ["daughters"]);
    }

    function test_mix() {
        change("many=20&uploaded=daughters:" + ago(1));
        const list = loaded(feed({ kind: "recent album", ids: ["album:shared"], count: 4 }));
        compare(list.newOnes(), ["daughters"]);
    }

    function test_lookupFails() {
        change("nonews=1&uploaded=daughters:" + ago(1));
        const list = loaded(album({}));
        compare(list.error, Errors.ErrorKind.NONE);
        compare(ids(list).sort(), ["daughters", "own"]);
    }

    // A look that hangs does not keep the photos waiting.
    function test_lookupHangs() {
        change("nonews=hold");
        const list = album({});
        tryVerify(function() { return list.photos.length === 2; }, 8000);
        compare(list.error, Errors.ErrorKind.NONE);
        change("");
    }

    // Changes of photo ask for nothing; a refresh asks once.
    function test_requests() {
        change("many=20&uploaded=daughters:" + ago(1));
        const list = loaded(feed({ kind: "recent album", ids: ["album:shared"], count: 4 }));
        const onward = function() {
            list.reachedEnd();
            tryVerify(function() { return !list.loading; });
        };
        onward();
        const before = searched();
        for (let turn = 0; turn < 10; turn++) {
            onward();
        }
        compare(lookups(before), []);
        list.refresh();
        onward();
        compare(lookups(before).length, 1);
    }

    // A large album is listed anew only at its end: new photos are still looked for at a refresh.
    function test_largeAlbum_data() {
        // `turns` until the second page of the list is in: a mix takes thirty a round.
        return [{ tag: "alone", kind: "album", ids: ["shared"], turns: 1 },
                { tag: "in a mix", kind: "album memories", ids: ["album:shared"], turns: 10 }];
    }

    function test_largeAlbum(data) {
        const large = "memories=none&extra=shared:600";
        change(large);
        const list = loaded(album({ kind: data.kind, ids: data.ids }));
        const onward = function() {
            list.reachedEnd();
            tryVerify(function() { return !list.loading; });
        };
        for (let turn = 0; turn < data.turns; turn++) {
            onward();
        }
        change(large + "&uploaded=daughters:" + ago(1));
        const before = searched();
        list.refresh();
        onward();
        tryVerify(function() { return list.newOnes().includes("daughters"); });
        verify(isNew(list, "daughters"));
        compare(lookups(before).length, 1);
    }

    // An album that is no longer shared has no news any more.
    function test_unshared() {
        change("uploaded=daughters:" + ago(1));
        const list = loaded(album({}));
        verify(isNew(list, "daughters"));
        change("unshared=1&uploaded=daughters:" + ago(1));
        list.refresh();
        tryVerify(function() { return !list.loading; });
        verify(!isNew(list, "daughters"));
    }

    // The next load brings a photo that has just come.
    function test_refresh() {
        change("");
        const list = loaded(album({}));
        change("added=1&uploaded=late:" + ago(0));
        list.refresh();
        tryVerify(function() { return list.newOnes().includes("late"); });
    }

    function test_otherSettings() {
        change("uploaded=daughters:" + ago(1));
        const list = loaded(album({}));
        list.kind = "recent";
        list.ids = [];
        tryVerify(function() { return list.listSource === list.chosenSource && !list.loading; });
        tryVerify(function() { return ids(list).includes("other-album"); });
        verify(!isNew(list, "daughters"));
    }

    // An answer for the settings before tells nothing.
    function test_lateAnswer() {
        change("uploaded=daughters:" + ago(1));
        const news = createTemporaryObject(newsOf, test);
        const source = Mix.open({ server: server, key: "key", kind: "album", ids: ["shared"], count: 30,
                                  shuffle: false, hidden: [], news: news });
        const got = { done: false };
        Mix.nextBatch(source, function() { got.done = true; });
        news.forget();
        tryVerify(function() { return got.done; });
        compare(news.newOnes(), []);
    }

    function photo(id, days) {
        return { id: id, createdAt: new Date(Date.now() - days * 86400000).toISOString() };
    }

    // The walk of a slideshow through `listed` old photos; returns what came in between, by step.
    function walk(news, steps, listed = 30) {
        const between = {};
        for (let step = 0; step < steps; step++) {
            const next = news.nextInterlude(listed, []);
            if (next !== "") {
                between[step] = next;
            }
            news.count([next || "old-" + step]);
        }
        return between;
    }

    function newsWith(photos) {
        const news = createTemporaryObject(newsOf, test);
        news.learn("x", "Family", photos);
        return news;
    }

    // Every fourth step one of several new ones, in turn.
    function test_inTurn() {
        const photos = [];
        for (let i = 0; i < 6; i++) {
            photos.push(photo("n" + i, 1));
        }
        const between = walk(newsWith(photos), 48);
        compare(Object.keys(between).join(), "0,4,8,12,16,20,24,28,32,36,40,44");
        compare(Object.values(between).slice(0, 6).sort().join(), "n0,n1,n2,n3,n4,n5");
        compare(Object.values(between).slice(6).join(), Object.values(between).slice(0, 6).join());
    }

    // The only new one comes back after twelve other photos.
    function test_apart() {
        compare(Object.keys(walk(newsWith([photo("a", 1)]), 40)).join(), "0,13,26,39");
    }

    function test_shortList() {
        compare(Object.keys(walk(newsWith([photo("a", 1)]), 40, 11)), []);
    }

    // One that has just come is next, before those waiting for their turn.
    function test_arrival() {
        const news = newsWith([photo("a", 2), photo("b", 2), photo("c", 2), photo("d", 2)]);
        walk(news, 2);
        news.learn("y", "Trip", [photo("late", 0)]);
        compare(news.nextInterlude(30, []), "late");
    }

    // On screen or coming next anyway: not in between as well.
    function test_barred() {
        const news = newsWith([photo("a", 1)]);
        compare(news.nextInterlude(30, ["a"]), "");
        compare(news.nextInterlude(30, []), "a");
    }

    // A week, also without the server.
    function test_week() {
        const news = createTemporaryObject(newsOf, test);
        news.learn("x", "Family", [photo("a", 6.9), photo("b", 7.1)]);
        compare(news.newOnes(), ["a"]);
        compare(news.mark({ taken: "" }, "a").album, "Family");
        compare(news.mark({ taken: "" }, "b").isNew, undefined);
        compare(news.mark(null, "a"), null);
    }

    // One album per load, in turn.
    function test_turns() {
        const news = createTemporaryObject(newsOf, test);
        compare([news.next(["a", "b"]), news.next(["a", "b"]), news.next(["a", "b"])], ["a", "b", "a"]);
    }

    // The photo of the day: a new one which has not had a day yet, also after a restart.
    function test_nextDay() {
        change("uploaded=daughters:" + ago(1) + ",own:" + ago(1));
        const widget = "news-" + Date.now();
        const start = function() {
            const list = createTemporaryObject(feeds, test,
                                               { serverUrl: server, apiKey: "key", kind: "album", ids: ["shared"] });
            const view = createTemporaryObject(views, test,
                                               { feed: list, widgetId: widget, sourceId: list.chosenSource });
            tryVerify(function() { return view.shownId !== "" && view.isCovering; });
            return view;
        };

        const had = [];
        for (let day = 0; day < 2; day++) {
            const view = start();
            had.push(view.shownId);
            // The next day: nothing is stored for it.
            Store.forget(widget);
            view.feed.destroy();
            view.destroy();
        }
        compare(had.sort(), ["daughters", "own"]);
    }

    function test_newOnes() {
        const news = createTemporaryObject(newsOf, test);
        const list = [photo("o", 30), photo("a", 1), photo("b", 1)];
        news.learn("x", "Family", list);
        compare(news.newOnes(list), ["a", "b"]);
    }

    // An own album with a public link and nobody else is not shared.
    function test_onlyLinked_data() {
        return test_versions_data();
    }

    function test_onlyLinked(data) {
        change("linked=1&uploaded=daughters:" + ago(1));
        const before = searched();
        const list = loaded(album({}, data.version));
        compare(lookups(before), []);
        verify(!isNew(list, "daughters"));
    }

    function until(isDone) {
        const end = Date.now() + 5000;
        while (!isDone() && Date.now() < end) {
            wait(1);
        }
        verify(isDone());
    }

    // A slideshow of the shared album with `count` photos, `fresh` of them new.
    function watch(count, fresh, changes = {}) {
        change(news(count, fresh));
        const list = loaded(feed(Object.assign(
            { kind: "album", ids: ["shared"], useAll: true, shuffle: false }, changes)));
        const view = createTemporaryObject(slideshows, test, { feed: list });
        until(function() { return view.shownId !== ""; });
        return view;
    }

    // e.g. "extra=shared:30&uploaded=shared-0020:2026-12-23"
    function news(count, fresh) {
        return "extra=shared:" + count + "&uploaded="
            + fresh.map(function(n) { return name(n) + ":" + ago(1); }).join();
    }

    function name(n) {
        return "shared-" + String(n).padStart(4, "0");
    }

    function turn(view, act) {
        const before = view.shownId;
        act();
        until(function() { return view.shownId !== before && view.shownId !== ""; });
        return view.shownId;
    }

    function on(view) {
        return turn(view, function() { view.advance(); });
    }

    function at(view, id) {
        return view.feed.photos.findIndex(function(p) { return p.id === id; });
    }

    // On until one comes in between, far into the list.
    function untilBetween(view, place) {
        for (let n = 0; n < 200; n++) {
            on(view);
            if (view._extra !== "" && at(view, view._place.id) >= place) {
                return;
            }
        }
        fail("nothing came in between");
    }

    function follower(view, id) {
        return view.feed.photos[(at(view, id) + 1) % view.feed.photos.length].id;
    }

    // The list stays as it is, and the walk goes on where it was.
    function test_between() {
        const view = watch(30, [20]);
        // Two more than added.
        compare(view.feed.photos.length, 32);
        let anchor = view.shownId;
        compare(on(view), name(20));
        compare(on(view), follower(view, anchor));
        untilBetween(view, 10);
        anchor = view._place.id;
        compare(turn(view, function() { view.goBack(); }), anchor);
        compare(on(view), follower(view, anchor));
    }

    function test_hideBetween() {
        const view = watch(42, [30]);
        untilBetween(view, 12);
        const anchor = view._place.id;
        const shown = view.shownId;
        const expected = follower(view, anchor) === shown ? follower(view, shown) : follower(view, anchor);
        turn(view, function() { view.feed.hidden = [shown]; });
        compare(view.shownId, expected);
        for (let n = 0; n < 30; n++) {
            verify(on(view) !== shown);
        }
    }

    // A second new one found at a refresh: next, and then on from the same place.
    function test_refreshFarIn() {
        const view = watch(42, [30]);
        for (let n = 0; n < 17; n++) {
            on(view);
        }
        const anchor = view._place.id;
        change(news(42, [30, 35]));
        view.feed.refresh();
        until(function() { return view.feed.newOnes().length === 2 && !view.feed.loading; });
        compare(on(view), name(35));
        compare(on(view), follower(view, anchor));
    }

    function test_jump() {
        const view = watch(42, [5]);
        turn(view, function() { view.showPhoto(name(25)); });
        compare(view._place.index, at(view, name(25)));
        let line = name(25);
        for (let n = 0; n < 8; n++) {
            const next = on(view);
            if (view._extra === "") {
                compare(next, follower(view, line));
                line = next;
            }
        }
    }

    // Many new ones in a mix: a quarter in between, and the walk through the list loses none.
    function test_manyInMix() {
        const fresh = [];
        for (let n = 12; n < 62; n++) {
            fresh.push(n);
        }
        const view = watch(62, fresh, { kind: "favorites album", ids: ["album:shared"], useAll: false, count: 30 });
        const seen = {};
        let between = 0;
        const steps = 320;
        for (let n = 0; n < steps; n++) {
            seen[on(view)] = true;
            between += view._extra !== "" ? 1 : 0;
            // As between two turns: rounds read in the background may arrive.
            wait(5);
        }
        verify(between > steps * 0.2 && between <= steps * 0.26, "between: " + between);
        const missing = [];
        for (let n = 0; n < 62; n++) {
            if (!seen[name(n)]) {
                missing.push(n);
            }
        }
        compare(missing, []);
    }

    // Random walks with fixed seeds: nothing twice in a row, nothing hidden, none left out.
    function test_randomWalks_data() {
        return [{ tag: "1", seed: 1 }, { tag: "2", seed: 2 }, { tag: "3", seed: 3 }];
    }

    function test_randomWalks(data) {
        let state = data.seed;
        const roll = function(sides) {
            state = (state * 48271) % 2147483647;
            return state % sides;
        };
        const view = watch(20 + roll(10), [roll(20), 2 + roll(17)]);
        const hidden = [];
        for (let n = 0; n < 60; n++) {
            const before = view.shownId;
            const what = roll(20);
            if (what < 3) {
                turn(view, function() { view.goBack(); });
            } else if (what === 3) {
                const photos = view.feed.photos.filter(function(p) { return p.id !== before; });
                turn(view, function() { view.showPhoto(photos[roll(photos.length)].id); });
            } else if (what === 4 && hidden.length < 3) {
                hidden.push(before);
                turn(view, function() { view.feed.hidden = hidden.slice(); });
            } else {
                on(view);
            }
            verify(view.shownId !== before);
            verify(!hidden.includes(view.shownId));
        }

        const seen = {};
        for (let n = 0; n < view.feed.photos.length * 2; n++) {
            seen[on(view)] = true;
        }
        compare(view.feed.photos.filter(function(p) { return !seen[p.id]; }), []);
    }

    function find(item, name) {
        return findChild(item, name);
    }

    function test_sticker_data() {
        const info = { taken: "2019-06-15T14:00:00.000Z", place: "", people: [], isNew: true, album: "Family" };
        return [
            { tag: "full", changes: {}, info: info, spoken: "New in album Family · " + june, shown: true },
            { tag: "no name", changes: {}, info: Object.assign({}, info, { album: "" }),
              spoken: "New · " + june, shown: true },
            { tag: "nothing else known", changes: {}, info: Object.assign({}, info, { taken: "" }),
              spoken: "New in album Family", shown: true },
            { tag: "medium", changes: { detail: "date" }, info: info,
              spoken: "New in album Family · " + june, shown: true },
            { tag: "small", changes: { detail: "photo" }, info: info, spoken: "", shown: false },
            { tag: "date and place off", changes: { showDateAndPlace: false }, info: info,
              spoken: "", shown: false },
            { tag: "not new", changes: {}, info: Object.assign({}, info, { isNew: false }),
              spoken: june, shown: false }
        ];
    }

    function test_sticker(data) {
        const caption = createTemporaryObject(captions, test,
                                              Object.assign({ info: data.info }, data.changes));
        compare(caption.spoken, data.spoken);
        compare(find(caption, "newSticker").visible, data.shown);
        compare(caption.visible, data.spoken !== "");
    }
}
