import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API
import "../../contents/ui/PhotoSource.js" as Source
import "../../contents/ui/Sizes.js" as Sizes

// "On this day": what Immich remembers, against tests/fake_immich.py.
FeedCase {
    id: test
    name: "OnThisDay"
    when: windowShown
    width: 400
    height: 300
    visible: true

    readonly property string june: Qt.locale().standaloneMonthName(5) + " 2019"
    readonly property int thisYear: new Date().getFullYear()

    Component { id: feeds; PhotoFeed {} }
    Component { id: captions; PhotoCaption { width: test.width } }
    Component { id: views; DailyPhotoView { width: 100; height: 100 } }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        const args = Array.from(arguments).slice(2);
        return (count === 1 ? one : many).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function makeFeed(settings) {
        return createTemporaryObject(feeds, test, Object.assign({
            serverUrl: server, apiKey: "key", kind: "memories"
        }, settings || {}));
    }

    function ids(feed) {
        return feed.photos.map(function(p) { return p.id; }).join(" ");
    }

    // The day on this computer's calendar.
    function today() {
        const now = new Date();
        const two = function(n) { return String(n).padStart(2, "0"); };
        return now.getFullYear() + "-" + two(now.getMonth() + 1) + "-" + two(now.getDate());
    }

    // The requests for memories since `before`, a length of requests().
    function asked(before) {
        return requests().slice(before).filter(function(p) { return p.includes("/memories?"); });
    }

    // Oldest years first; no videos, nothing archived. Each version wants the day its own way.
    function test_source_data() {
        return [
            { tag: "v2", times: [""] },
            { tag: "v3", times: ["", "T00:00:00.000Z"] },
            { tag: "v4", times: [""] }
        ];
    }
    function test_source(data) {
        const before = requests().length;
        const feed = makeFeed({ serverUrl: "http://127.0.0.1:18283/" + data.tag });
        until(function() { return feed.photos.length > 0; });

        compare(ids(feed), "daughters other-album own");
        compare(feed.error, Errors.ErrorKind.NONE);
        compare(asked(before), data.times.map(function(time) {
            return "/" + data.tag + "/api/memories?type=on_this_day&for=" + today() + time;
        }));
    }

    // All of them, however many photos are set; mixed only when asked for.
    function test_countAndShuffle() {
        const feed = makeFeed({ count: 1 });
        until(function() { return feed.photos.length > 0; });
        compare(feed.photos.length, 3);

        feed.shuffle = true;
        feed.useAll = true;
        until(function() { return !feed.loading && feed.photos.length === 3; });
        compare(ids(feed).split(" ").sort().join(" "), "daughters other-album own");
    }

    // A day without a memory, or with nothing left of it, shows the newest photos.
    function test_nothingToRemember_data() {
        const rows = [];
        for (const version of ["v2", "v3", "v4"]) {
            rows.push({ tag: version + " none", version: version, memories: "none" });
            rows.push({ tag: version + " all gone", version: version, memories: "archived,video" });
        }
        return rows;
    }
    function test_nothingToRemember(data) {
        change("memories=" + data.memories);
        const feed = makeFeed({ serverUrl: "http://127.0.0.1:18283/" + data.version });
        until(function() { return feed.photos.length > 0; });

        compare(ids(feed), "own other-album");
        compare(feed.error, Errors.ErrorKind.NONE);
        feed.lookUp("own");
        until(function() { return feed.info("own") !== null; });
        verify(!feed.info("own").isMemory);
    }

    // A key from before this source lacks the right to read memories.
    function test_missingRight() {
        change("fail=403&only=memories");
        const feed = makeFeed();
        until(function() { return feed.error !== Errors.ErrorKind.NONE; });
        compare(feed.error, Errors.ErrorKind.PERMISSION);
        compare(feed.photos.length, 0);

        change("rights=asset.read,asset.view,asset.update,album.read,person.read");
        const got = { lacking: null };
        API.checkKey(server, "key", function(err, lacking) { got.lacking = lacking; });
        until(function() { return got.lacking !== null; });
        compare(got.lacking, ["memory.read"]);
    }

    // Other sources need no memories.
    function test_otherSourcesDoNotAsk() {
        const before = requests().length;
        const feed = makeFeed({ kind: "recent" });
        until(function() { return feed.photos.length > 0; });
        verify(!feed.isOutdated());
        compare(asked(before).length, 0);
    }

    // As after midnight or a night asleep: the list is of yesterday.
    function test_newDay() {
        const feed = makeFeed();
        until(function() { return feed.photos.length > 0; });
        verify(!feed.isOutdated());

        change("memories=own");
        const before = requests().length;
        makeOld(feed);
        lookAtClock(feed);
        // Asked once, however often the clock is looked at.
        lookAtClock(feed);

        until(function() { return ids(feed) === "own"; });
        verify(!feed.isOutdated());
        compare(asked(before).length, 1);
    }

    // The photo of the day does not come from yesterday's memories.
    function test_dailyPhotoOfNewDay() {
        change("memories=daughters");
        const feed = makeFeed();
        until(function() { return feed.photos.length > 0; });
        makeOld(feed);
        change("memories=own");

        const view = createTemporaryObject(views, test, {
            feed: feed, widgetId: "onThisDay" + Date.now(), sourceId: feed.chosenSource
        });
        // One of yesterday's may show meanwhile.
        until(function() { return view.shownId === "own"; });
    }

    function test_yearsAgo_data() {
        const rows = [];
        for (const years of [1, 6]) {
            const ago = years === 1 ? "1 year ago" : "6 years ago";
            rows.push({ tag: "full " + years, years: years, detail: Sizes.Detail.FULL,
                        text: ago + " · Hamburg, ", tail: true });
            rows.push({ tag: "medium " + years, years: years, detail: Sizes.Detail.DATE, text: ago });
        }
        return rows;
    }
    function test_yearsAgo(data) {
        const year = thisYear - data.years;
        const info = { taken: year + "-06-15T14:00:00.000Z", place: "Hamburg", people: [], isMemory: true };
        const caption = createTemporaryObject(captions, test, { info: info, detail: data.detail });
        const date = Qt.locale().standaloneMonthName(5) + " " + year;
        compare(caption.text, data.tail ? data.text + date : data.text);

        caption.showDateAndPlace = false;
        compare(caption.text, "");
    }

    // Said for a remembered photo alone, with the years from the date it was taken.
    function test_captionFromServer() {
        const feed = makeFeed();
        until(function() { return feed.photos.length > 0; });
        feed.lookUp("own");
        until(function() { return feed.info("own") !== null; });
        const caption = createTemporaryObject(captions, test, { info: feed.info("own") });
        const ago = (thisYear - 2019) + " years ago";
        compare(caption.text, ago + " · Hamburg, " + june + " · Lina and Ruth");

        feed.kind = "recent";
        until(function() { return ids(feed) === "own other-album"; });
        feed.lookUp("own");
        until(function() { return feed.info("own") !== null; });
        caption.info = feed.info("own");
        compare(caption.text, "Hamburg, " + june + " · Lina and Ruth");
    }

    // A day whose memories are all hidden here goes on as one without any.
    function test_allHidden() {
        change("memories=daughters");
        const feed = makeFeed({ hidden: ["daughters"] });
        until(function() { return ids(feed) === "own other-album"; });
        verify(!feed.allHidden);
    }

    function test_hiddenDuringTheDay() {
        change("memories=daughters");
        const feed = makeFeed();
        until(function() { return ids(feed) === "daughters"; });
        feed.hidden = ["daughters"];
        until(function() { return ids(feed) === "own other-album"; });
        verify(!feed.allHidden);
    }

    // Some of them hidden: the others stay.
    function test_someHidden() {
        const feed = makeFeed({ hidden: ["daughters"] });
        until(function() { return feed.photos.length > 0; });
        compare(ids(feed), "other-album own");
    }

    function remembers(feed, id) {
        feed.lookUp(id);
        until(function() { return feed.info(id) !== null; });
        return feed.info(id).isMemory === true;
    }

    // Every memory hidden and also the newest photos: asked once more, then "all hidden" stays.
    function test_allHiddenIsNewest_data() {
        return [
            { tag: "one photo", memories: "own", count: 1, hidden: ["own"] },
            { tag: "small library", memories: "own,other-album", count: 30, hidden: ["own", "other-album"] }
        ];
    }
    function test_allHiddenIsNewest(data) {
        change("memories=" + data.memories);
        const feed = makeFeed({ count: data.count });
        until(function() { return feed.photos.length > 0; });

        const before = requests().length;
        feed.hidden = data.hidden;
        wait(1000);
        compare(asked(before).length, 1);
        verify(feed.allHidden);
        verify(!feed.loading);
    }

    // As the views do for a photo the server no longer shows.
    function lose(feed, how, id, memories) {
        change(how + "=" + id + "&memories=" + memories);
        feed.drop(id);
    }

    // One way of running out, see test_noMemoryLeft_data.
    function loseMemories(feed, data) {
        switch (data.way) {
        case "hidden":
            feed.hidden = ["daughters"];
            return;
        case "archived":
        case "deleted":
        case "trashed":
            lose(feed, data.way, "daughters", data.memories);
            return;
        case "refresh":
            change("archived=daughters&memories=daughters");
            feed.refresh();
            // A list in the middle of a mix waits: the view asks about its photo.
            if (data.all) {
                feed.drop("daughters");
            }
            return;
        case "one by one":
            lose(feed, "archived", "daughters", data.memories);
            compare(ids(feed), "own");
            change("archived=daughters,own&memories=" + data.memories);
            feed.drop("own");
            return;
        case "hidden and gone":
            feed.hidden = ["own"];
            lose(feed, "archived", "daughters", data.memories);
            return;
        case "new day":
            makeOld(feed);
            lose(feed, "archived", "daughters", data.memories);
            return;
        default:
            feed.drop("daughters");
        }
    }

    // Every way the memories run out: the newest photos come, asked for once.
    function test_noMemoryLeft_data() {
        const ways = [
            { way: "hidden", left: "own other-album" },
            { way: "archived", left: "own other-album" },
            { way: "deleted", left: "own other-album" },
            { way: "trashed", left: "own other-album" },
            { way: "refresh", left: "own other-album" },
            { way: "one by one", memories: "daughters,own", left: "other-album" },
            { way: "hidden and gone", memories: "daughters,own", left: "other-album" },
            { way: "new day", left: "own other-album" },
            // The server's memories still name it: not taken again, so no asking without end.
            { way: "still named", left: "own other-album" }
        ];
        const rows = [];
        ways.forEach(function(w) {
            rows.push(Object.assign({ tag: w.way, all: false, memories: "daughters" }, w));
            rows.push(Object.assign({ tag: w.way + ", all mixed", all: true, memories: "daughters" }, w));
        });
        return rows;
    }
    function test_noMemoryLeft(data) {
        change("memories=" + data.memories);
        const feed = makeFeed({ useAll: data.all, shuffle: data.all });
        until(function() { return feed.photos.length > 0; });
        const before = requests().length;

        loseMemories(feed, data);

        const sorted = function(text) { return text.split(" ").sort().join(" "); };
        tryVerify(function() { return !feed.loading && sorted(ids(feed)) === sorted(data.left); });
        wait(300);
        compare(asked(before).length, 1);
        compare(feed.error, Errors.ErrorKind.NONE);
        verify(!feed.allHidden);
    }

    // Without an answer for the memories: said and tried again with the usual pauses, no loop.
    function test_noMemoryLeftNoAnswer_data() {
        const rows = [];
        [["hidden", 503], ["gone", 503], ["hidden", 403], ["gone", 403]].forEach(function(r) {
            const name = r[0] + (r[1] === 403 ? ", right gone" : ", server away");
            rows.push({ tag: name, way: r[0], fail: r[1], all: false });
            rows.push({ tag: name + ", all mixed", way: r[0], fail: r[1], all: true });
        });
        return rows;
    }
    function test_noMemoryLeftNoAnswer(data) {
        change("memories=daughters");
        const feed = makeFeed({ useAll: data.all, shuffle: data.all, firstRetry: 100000 });
        until(function() { return feed.photos.length > 0; });

        change("fail=" + data.fail + "&only=memories&memories=daughters");
        const before = requests().length;
        if (data.way === "hidden") {
            feed.hidden = ["daughters"];
        } else {
            feed.drop("daughters");
        }
        until(function() { return isWaiting(feed); });
        feed.hidden = ["daughters", "own"];
        feed.drop("daughters");
        feed.refresh();
        wait(300);

        // One for the empty list; refresh() looks by itself.
        compare(asked(before).length, 2);
        verify(feed.error !== Errors.ErrorKind.NONE);
        verify(isWaiting(feed));
    }

    // The photo of the day is the only memory and is archived: one of the newest follows.
    function test_dailyOnlyMemoryGone_data() {
        return [{ tag: "one of the day", all: false }, { tag: "all mixed", all: true }];
    }
    function test_dailyOnlyMemoryGone(data) {
        change("memories=daughters");
        const feed = makeFeed({ keepsPlace: false, useAll: data.all, shuffle: data.all });
        const view = createTemporaryObject(views, test, {
            feed: feed, widgetId: "memory-gone-" + Date.now(), sourceId: feed.chosenSource
        });
        until(function() { return view.shownId === "daughters" && view.isCovering; });
        const before = requests().length;

        change("archived=daughters&memories=daughters");
        view._checkedAt = 0;
        view.update();
        tryVerify(function() { return view.shownId !== "daughters" && view.shownId !== ""; });
        compare(asked(before).length, 1);
    }

    // Another source without its choice, or no key: nothing to ask at midnight.
    function test_newDayNothingChosen_data() {
        return [
            { tag: "no album", changes: { kind: "album" }, error: Errors.ErrorKind.NO_ALBUM },
            { tag: "no key", changes: { apiKey: "" }, error: Errors.ErrorKind.NOT_CONNECTED }
        ];
    }
    function test_newDayNothingChosen(data) {
        const feed = makeFeed();
        until(function() { return feed.photos.length > 0; });
        makeOld(feed);
        for (const name in data.changes) {
            feed[name] = data.changes[name];
        }
        until(function() { return feed.error === data.error; });

        const before = requests().length;
        lookAtClock(feed);
        wait(100);
        verify(!feed.loading);
        compare(feed.error, data.error);
        compare(requests().length, before + 1);
    }

    // The new list names the same photos: what is remembered is new all the same.
    function test_sameIdsNewDay_data() {
        return [
            { tag: "no longer", before: "own", after: "none", was: true },
            { tag: "now", before: "none", after: "own", was: false }
        ];
    }
    function test_sameIdsNewDay(data) {
        change("memories=" + data.before);
        const feed = makeFeed({ count: 1 });
        until(function() { return ids(feed) === "own"; });
        compare(remembers(feed, "own"), data.was);

        change("memories=" + data.after);
        makeOld(feed);
        lookAtClock(feed);
        until(function() { return !feed.loading; });
        compare(ids(feed), "own");
        compare(remembers(feed, "own"), !data.was);
    }

    // The list ends after midnight, before the clock was looked at: the photo kept in front is
    // yesterday's.
    function test_endAfterMidnight() {
        change("memories=daughters");
        const feed = makeFeed({ shuffle: true, useAll: true });
        until(function() { return ids(feed) === "daughters"; });
        verify(remembers(feed, "daughters"));
        feed.refresh();

        change("memories=own");
        makeOld(feed);
        feed.reachedEnd();
        until(function() { return ids(feed) === "daughters own"; });
        verify(remembers(feed, "own"));
        verify(!remembers(feed, "daughters"));
    }

    // Midnight while nobody looks: nothing is asked until somebody does, then once.
    function test_newDayWhileResting_data() {
        return [{ tag: "clock looked", looks: 3 }, { tag: "woke first", looks: 0 }];
    }
    function test_newDayWhileResting(data) {
        const feed = makeFeed();
        until(function() { return feed.photos.length > 0; });
        verify(remembers(feed, "own"));

        const before = requests().length;
        feed.isUnwatched = true;
        makeOld(feed);
        for (let i = 0; i < data.looks; i++) {
            lookAtClock(feed);
        }
        wait(100);
        compare(asked(before).length, 0);

        feed.isUnwatched = false;
        until(function() { return !isOld(feed); });
        wait(100);
        compare(asked(before).length, 1);
        verify(remembers(feed, "own"));
    }

    // Outlives the step, which asks it while it goes.
    ServerLink { id: serverLink }
    Component { id: steps; SetupPhotosStep { width: test.width } }

    // In the setup the card says what the key lacks, and why it cannot be finished.
    function test_cardSaysRight() {
        const step = createTemporaryObject(steps, test, {
            link: serverLink, choice: { contentSource: "memories" },
            lacking: ["memory.read"]
        });
        const says = "The key is missing: memory.read (show photos from earlier years)";
        compare(findChild(step, "memories").note, says);
        verify(findChild(step, "chooseNote").visible);
        compare(findChild(step, "chooseNote").text, says);
    }

    // Without an answer at midnight.
    function test_newDayServerAway() {
        const feed = makeFeed({ firstRetry: 100000 });
        until(function() { return feed.photos.length > 0; });
        change("fail=500");
        makeOld(feed);
        lookAtClock(feed);
        until(function() { return isWaiting(feed); });
        const before = requests().length;
        lookAtClock(feed);
        wait(100);

        // Yesterday's photos stay, and the pause between tries is kept.
        compare(feed.photos.length, 3);
        compare(asked(before).length, 0);
    }

    // Just after midnight it is already today, also east of UTC; tests/run.sh runs this there too.
    function test_localDay() {
        compare(Source.dayOf(new Date(2026, 11, 24, 0, 10)), "2026-12-24");
        compare(Source.dayOf(new Date(2026, 0, 1, 23, 50)), "2026-01-01");
    }
}
