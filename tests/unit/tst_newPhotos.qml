import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/DailyStore.js" as Store
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/SourceMix.js" as Mix

// What came new into a chosen shared album: first, then every fourth photo, with a sticker.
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
        compare(ids(list)[1], "daughters");
    }

    // An old photo that came today counts, also outside the period.
    function test_period_data() {
        return [{ tag: "v2", version: "v2" }, { tag: "v4", version: "v4" }];
    }

    function test_period(data) {
        change("uploaded=daughters:" + ago(0) + "&taken=daughters:2001-01-01,own:" + ago(5));
        const list = loaded(album({ period: "year" }, data.version));
        compare(ids(list), ["own", "daughters"]);
    }

    function test_mix() {
        change("many=20&uploaded=daughters:" + ago(1));
        const list = loaded(feed({ kind: "recent album", ids: ["album:shared"], count: 4 }));
        compare(ids(list)[1], "daughters");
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
            verify(ids(list).includes("daughters"));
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
        tryVerify(function() { return ids(list).includes("daughters"); });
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

    // The next load brings a photo that has just come, right after the one on screen.
    function test_refresh() {
        change("");
        const list = loaded(album({}));
        change("added=1&uploaded=late:" + ago(0));
        list.refresh();
        tryVerify(function() { return ids(list).includes("late"); });
        compare(ids(list)[1], "late");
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
        compare(news.photos(), []);
    }

    function photo(id, days) {
        return { id: id, createdAt: new Date(Date.now() - days * 86400000).toISOString() };
    }

    // Every fourth a new one, in turn; all others stay, in their order.
    function test_woven() {
        const news = createTemporaryObject(newsOf, test);
        const old = [];
        for (let i = 0; i < 9; i++) {
            old.push(photo("o" + i, 30));
        }
        const list = old.concat([photo("a", 1), photo("b", 2)]);
        compare(news.woven(list), list);
        news.learn("x", "Family", list);
        compare(news.woven(list).map(function(p) { return p.id; }).join(),
                "o0,a,o1,o2,o3,b,o4,o5,o6,a,o7,o8");
    }

    // More new ones than there is room for: none is left out.
    function test_wovenManyNew() {
        const news = createTemporaryObject(newsOf, test);
        const list = [photo("o", 30), photo("a", 1), photo("b", 1), photo("c", 1)];
        news.learn("x", "Family", list);
        compare(news.woven(list).map(function(p) { return p.id; }).join(), "o,a,b,c");
    }

    // A week, also without the server.
    function test_week() {
        const news = createTemporaryObject(newsOf, test);
        news.learn("x", "Family", [photo("a", 6.9), photo("b", 7.1)]);
        compare(news.photos().map(function(p) { return p.id; }), ["a"]);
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
