import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API
import "../../contents/ui/Framing.js" as Framing

// Two portraits side by side: which photos, in which order, and what can be done with them.
TestCase {
    id: test
    name: "Pairs"
    when: windowShown
    width: 800
    height: 400
    visible: true

    readonly property string server: "http://127.0.0.1:18283/v4"
    // A wide area for two, a narrow one for one.
    readonly property int wide: 640
    readonly property int narrow: 300
    readonly property var tall: ({ width: 300, height: 400 })

    Component { id: feeds; FakeFeed {} }
    Component { id: views; SlideshowView { width: test.wide; height: 360; intervalSeconds: 3600 } }
    Component { id: spies; SignalSpy {} }
    Component {
        id: configs
        QtObject {
            property var hiddenPhotos: []
            property bool showDateAndPlace: true
            property bool showPeople: true
        }
    }
    Component { id: actionSets; PhotoActions {} }
    Component { id: controlSets; PhotoControls { width: test.wide; height: 360 } }
    Component { id: menus; PhotoMenu {} }
    // A list that begins anew at its end, as shuffled ones do.
    Component {
        id: shuffledFeeds
        PhotoFeed {
            serverUrl: test.server
            apiKey: "key"
            kind: "people"
            ids: ["models"]
            useAll: true
            shuffle: true
            widgetId: "pairs-restart"
            hidden: ["broad-b"]
        }
    }
    // Tells about photos as PhotoFeed does, and forgets like a new list after an edit.
    Component {
        id: tellingFeeds
        FakeFeed {
            property var infos: ({})
            property var askedAbout: []
            function info(id) { return infos[id] || null; }
            function askAbout(id) { askedAbout = askedAbout.concat([id]); }
        }
    }
    Component { id: faders; PhotoFader { width: test.wide; height: 360 } }

    property var made: []

    // What looks at the others goes first.
    function cleanup() {
        made.forEach(function(object) { object.destroy(); });
        made = [];
        wait(0);
    }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    // Ids with "tall" are portraits, and their pictures too; the list knows the shape of each.
    function list(ids) {
        return ids.map(function(id) {
            const shape = id.startsWith("tall") ? { width: 6, height: 12 } : { width: 12, height: 6 };
            return { id: id, shape: id.includes("unknown") ? null : shape };
        });
    }

    function start(ids, properties) {
        const feed = createTemporaryObject(feeds, test);
        feed.photos = list(ids);
        const view = createTemporaryObject(views, test, Object.assign({ feed: feed }, properties || {}));
        return { feed: feed, view: view };
    }

    // What is on screen, e.g. "tall-a+tall-b"
    function seen(view) {
        return [view.shownId, view.partnerId].filter(Boolean).join("+");
    }

    function step(view, how, expected) {
        view[how]();
        tryVerify(function() { return seen(view) === expected; }, 3000, expected + ", not " + seen(view));
    }

    function test_whichTwoPair_data() {
        const landscape = { width: 400, height: 300 };
        const square = { width: 100, height: 100 };
        return [
            { tag: "wide area", first: tall, second: tall, width: 640, height: 360, pair: true },
            { tag: "very wide area", first: tall, second: tall, width: 1200, height: 300, pair: true },
            { tag: "one still fills enough", first: tall, second: tall, width: 540, height: 360, pair: false },
            { tag: "square area", first: tall, second: tall, width: 400, height: 400, pair: false },
            { tag: "tall area", first: tall, second: tall, width: 300, height: 600, pair: false },
            { tag: "landscape first", first: landscape, second: tall, width: 1600, height: 300, pair: false },
            { tag: "landscape second", first: tall, second: landscape, width: 640, height: 360, pair: false },
            { tag: "square", first: square, second: tall, width: 640, height: 360, pair: false },
            { tag: "no area", first: tall, second: tall, width: 0, height: 0, pair: false },
            { tag: "unread", first: { width: 0, height: 0 }, second: tall, width: 640, height: 360, pair: false }
        ];
    }

    function test_whichTwoPair(data) {
        const area = { width: data.width, height: data.height };
        compare(Framing.isPairing(data.first, data.second, area, 4, Framing.Unfit.WHOLE), data.pair);
    }

    // A small widget cuts instead of showing a backdrop: nothing to fill.
    function test_noPairWhereAPhotoIsCut() {
        compare(Framing.isPairing(tall, tall, { width: 640, height: 360 }, 4, Framing.Unfit.CUT), false);
    }

    // Every photo once, the pair again on the way back, and the next pass the same.
    function test_orderAndBack() {
        const s = start(["broad-1", "tall-2", "broad-3", "tall-4", "broad-5"]);
        tryCompare(s.view, "shownId", "broad-1");
        step(s.view, "advance", "tall-2+tall-4");
        step(s.view, "advance", "broad-3");
        step(s.view, "advance", "broad-5");
        step(s.view, "goBack", "broad-3");
        step(s.view, "goBack", "tall-2+tall-4");
        step(s.view, "goBack", "broad-1");
        step(s.view, "goBack", "broad-5");
        step(s.view, "advance", "broad-1");
        step(s.view, "advance", "tall-2+tall-4");
        step(s.view, "advance", "broad-3");
    }

    // One in between stands alone; back from it comes the pair before, on from it what follows.
    function test_between() {
        const s = start(["broad-1", "tall-2", "broad-3", "tall-4", "broad-5"]);
        tryCompare(s.view, "shownId", "broad-1");
        step(s.view, "advance", "tall-2+tall-4");
        s.feed.between = "tall-new";
        step(s.view, "advance", "tall-new");
        step(s.view, "goBack", "tall-2+tall-4");
        s.feed.between = "tall-new";
        step(s.view, "advance", "tall-new");
        step(s.view, "advance", "broad-3");
    }

    // The last one stands beside an earlier one: the list still asks for more.
    function test_asksForMoreBeforeAPartnerAtTheEnd() {
        const s = start(["broad-1", "tall-2", "tall-3"]);
        tryCompare(s.view, "shownId", "broad-1");
        compare(s.feed.ends, 0);
        step(s.view, "advance", "tall-2+tall-3");
        compare(s.feed.ends, 1);
        step(s.view, "advance", "broad-1");
    }

    function test_partnerIsNear() {
        const s = start(["tall-1", "broad-2", "broad-3", "broad-4", "broad-5", "tall-6"]);
        tryCompare(s.view, "shownId", "tall-1");
        compare(s.view.partnerId, "");
        step(s.view, "advance", "broad-2");
    }

    function test_noShapeNoPair() {
        const s = start(["tall-1", "tall-unknown-2", "broad-3"]);
        tryCompare(s.view, "shownId", "tall-1");
        compare(s.view.partnerId, "");
    }

    // A kept photo has its shape with what is known of it.
    function test_keptPhotosPair() {
        const feed = createTemporaryObject(feeds, test);
        feed.photos = ["tall-1", "tall-2"].map(function(id) {
            return { id: id, info: { shape: { width: 6, height: 12 } } };
        });
        const view = createTemporaryObject(views, test, { feed: feed });
        tryVerify(function() { return seen(view) === "tall-1+tall-2"; });
        // Nothing else to go to.
        compare(view.canBrowse, false);
    }

    // Both come in one fade, not one after the other.
    function test_bothArriveTogether() {
        const s = start(["broad-1", "tall-2", "slow-tall-3"]);
        s.feed.photos[2].shape = { width: 6, height: 12 };
        tryCompare(s.view, "shownId", "broad-1");
        s.view.advance();
        wait(300);
        compare(seen(s.view), "broad-1");
        tryVerify(function() { return seen(s.view) === "tall-2+slow-tall-3"; });
    }

    function test_oneOfTwoDoesNotCome_data() {
        return [
            { tag: "second", ids: ["tall-1", "missing-2", "broad-3"], shown: "tall-1", next: "broad-3" },
            { tag: "first", ids: ["missing-1", "tall-2", "broad-3"], shown: "tall-2", next: "broad-3" }
        ];
    }

    function test_oneOfTwoDoesNotCome(data) {
        const feed = createTemporaryObject(feeds, test);
        feed.photos = data.ids.map(function(id) {
            return { id: id, shape: id.startsWith("broad") ? null : { width: 6, height: 12 } };
        });
        const view = createTemporaryObject(views, test, { feed: feed });
        tryCompare(view, "shownId", data.shown);
        compare(view.partnerId, "");
        step(view, "advance", data.next);
    }

    // Narrower, the first stands alone at once; wider, both again, without a fade or a fetch.
    function test_resize() {
        const s = start(["tall-1", "tall-2", "broad-3"]);
        tryVerify(function() { return seen(s.view) === "tall-1+tall-2"; });
        const fetched = s.feed.asked.length;
        s.view.width = narrow;
        compare(seen(s.view), "tall-1");
        s.view.width = wide;
        compare(seen(s.view), "tall-1+tall-2");
        compare(s.feed.asked.length, fetched);
    }

    // Where the two no longer fit, the second comes at its own place.
    function test_partnerHasItsTurnWhereNarrow() {
        const s = start(["tall-1", "tall-2", "broad-3"]);
        tryVerify(function() { return seen(s.view) === "tall-1+tall-2"; });
        s.view.width = narrow;
        step(s.view, "advance", "tall-2");
    }

    function test_oneLeavesTheOtherStays_data() {
        return [
            { tag: "second gone", how: "drop", id: "tall-2", left: "tall-1" },
            { tag: "first gone", how: "drop", id: "tall-1", left: "tall-2" },
            { tag: "second hidden", how: "hide", id: "tall-2", left: "tall-1" },
            { tag: "first hidden", how: "hide", id: "tall-1", left: "tall-2" }
        ];
    }

    function test_oneLeavesTheOtherStays(data) {
        const s = start(["tall-1", "tall-2", "broad-3"]);
        tryVerify(function() { return seen(s.view) === "tall-1+tall-2"; });
        const fetched = s.feed.asked.length;
        if (data.how === "hide") {
            s.feed.hidden = [data.id];
            s.feed.photos = s.feed.photos.filter(function(p) { return p.id !== data.id; });
        } else {
            s.feed.drop(data.id);
        }
        compare(seen(s.view), data.left);
        compare(s.feed.asked.length, fetched);
        step(s.view, "advance", "broad-3");
    }

    // The large view shows one, goes one by one, and both come back where nothing was browsed.
    function test_large() {
        const s = start(["tall-1", "tall-2", "broad-3"]);
        tryVerify(function() { return seen(s.view) === "tall-1+tall-2"; });
        const fetched = s.feed.asked.length;
        const first = s.view.shownSource;

        s.view.isEnlarged = true;
        compare(seen(s.view), "tall-1");
        s.view.showPhoto("tall-2");
        compare(seen(s.view), "tall-2");
        verify(s.view.shownSource !== first);
        compare(s.feed.asked.length, fetched);

        s.view.isEnlarged = false;
        compare(seen(s.view), "tall-1+tall-2");

        s.view.isEnlarged = true;
        step(s.view, "advance", "tall-2");
        step(s.view, "advance", "broad-3");
        step(s.view, "goBack", "tall-2");
        step(s.view, "goBack", "tall-1");
    }

    // Hidden in the large view: the next of the list comes, not the one that stood beside it.
    function test_hiddenInTheLargeView() {
        const s = start(["tall-1", "broad-2", "tall-3"]);
        tryVerify(function() { return seen(s.view) === "tall-1+tall-3"; });
        s.view.isEnlarged = true;
        s.feed.hidden = ["tall-1"];
        s.feed.photos = list(["broad-2", "tall-3"]);
        tryVerify(function() { return seen(s.view) === "broad-2"; }, 3000, seen(s.view));
    }

    // Looking at the first one while narrow does not end the pair.
    function test_pairSurvivesANarrowVisit() {
        const s = start(["tall-1", "broad-2", "tall-3"]);
        tryVerify(function() { return seen(s.view) === "tall-1+tall-3"; });
        s.view.width = narrow;
        step(s.view, "advance", "broad-2");
        step(s.view, "goBack", "tall-1");
        s.view.width = wide;
        step(s.view, "advance", "broad-2");
        step(s.view, "goBack", "tall-1+tall-3");
    }

    // One that comes after it was given up on is not read any more.
    function test_lateSecondStaysAway() {
        const feed = createTemporaryObject(feeds, test);
        const fader = createTemporaryObject(faders, test, { feed: feed, timeout: 200, fadeDuration: 50 });
        fader.show("tall-1", "slow-tall-2");
        tryCompare(fader, "shownId", "tall-1");
        compare(fader.secondId, "");
        wait(800);
        const read = Array.from(fader.children).filter(function(c) {
            return c.hasOwnProperty("isWhole") && String(c.source) !== "";
        });
        compare(read.length, 1);
    }

    // ---- With the buttons on it ----

    function full(ids) {
        const s = start(ids);
        const settings = createTemporaryObject(configs, test);
        s.actions = createTemporaryObject(actionSets, test, { feed: s.feed, settings: settings });
        s.actions.view = s.view;
        s.controls = createTemporaryObject(controlSets, test, { actions: s.actions });
        s.asked = createTemporaryObject(spies, test, { target: s.actions, signalName: "largeRequested" });
        made = [s.asked, s.controls, s.actions, s.view];
        tryVerify(function() { return seen(s.view) === "tall-1+tall-2"; });
        return s;
    }

    function test_noHeartNorHidingForTwo() {
        const s = full(["tall-1", "tall-2"]);
        verify(s.actions.isPair);
        verify(!findChild(s.controls, "favorite").visible);
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        made.unshift(menu);
        const texts = menu.entries.filter(function(e) { return e.visible; }).map(function(e) { return e.text; });
        verify(!texts.includes("Add to favorites"), texts);
        verify(!texts.includes("Don't show this photo again"), texts);
        verify(texts.includes("View large"), texts);

        s.view.width = narrow;
        verify(!s.actions.isPair);
        verify(findChild(s.controls, "favorite").visible);
    }

    function test_clickOpensThatOne() {
        const s = full(["tall-1", "tall-2"]);
        mouseClick(s.controls, wide * 0.25, 100);
        compare(s.asked.signalArguments[0][0], "tall-1");
        mouseClick(s.controls, wide * 0.75, 100);
        compare(s.asked.signalArguments[1][0], "tall-2");
        // The button in the bar
        findChild(s.controls, "large").clicked();
        compare(s.asked.signalArguments[2][0], "tall-1");
    }

    function test_keyboardReachesBoth() {
        const s = full(["tall-1", "tall-2"]);
        const first = findChild(s.controls, "firstHalf");
        const second = findChild(s.controls, "secondHalf");
        compare(first.Accessible.name, "View the first photo large");
        compare(second.Accessible.name, "View the second photo large");
        first.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Tab);
        verify(second.activeFocus);
        keyClick(Qt.Key_Return);
        compare(s.asked.signalArguments[0][0], "tall-2");
    }

    // ---- What leaves, and what is on its way ----

    function test_leftTheList_data() {
        return [
            { tag: "second", without: "tall-2", left: "tall-1", next: "broad-3" },
            { tag: "first", without: "tall-1", left: "tall-2", next: "broad-3" }
        ];
    }

    // As a single photo: gone from the screen with the new list, without a fetch.
    function test_leftTheList(data) {
        const s = start(["tall-1", "tall-2", "broad-3"]);
        tryVerify(function() { return seen(s.view) === "tall-1+tall-2"; });
        const fetched = s.feed.asked.length;
        s.feed.photos = s.feed.photos.filter(function(p) { return p.id !== data.without; });
        compare(seen(s.view), data.left);
        compare(s.feed.asked.length, fetched);
        step(s.view, "advance", data.next);
    }

    // Those between the two have not had their turn yet.
    function test_firstLeftNoneIsPassedOver() {
        const s = start(["tall-1", "broad-2", "tall-3", "broad-4"]);
        tryVerify(function() { return seen(s.view) === "tall-1+tall-3"; });
        s.feed.photos = s.feed.photos.slice(1);
        compare(seen(s.view), "tall-3");
        step(s.view, "advance", "broad-2");
    }

    function test_partnerLeavesOnItsWay_data() {
        return [{ tag: "gone", how: "drop" }, { tag: "no longer listed", how: "list" }];
    }

    function test_partnerLeavesOnItsWay(data) {
        const s = start(["broad-1", "tall-2", "slow-tall-3"]);
        s.feed.photos[2].shape = { width: 6, height: 12 };
        tryCompare(s.view, "shownId", "broad-1");
        s.view.advance();
        if (data.how === "drop") {
            s.feed.drop("slow-tall-3");
        } else {
            s.feed.photos = s.feed.photos.slice(0, 2);
        }
        tryCompare(s.view, "shownId", "tall-2");
        wait(900);
        compare(seen(s.view), "tall-2");
    }

    // Closed while a photo is on its way: the place stays at that one.
    function test_largeClosedOnTheWay() {
        const s = start(["broad-1", "slow-broad-2", "broad-3"]);
        tryCompare(s.view, "shownId", "broad-1");
        s.view.isEnlarged = true;
        s.view.advance();
        s.view.isEnlarged = false;
        tryCompare(s.view, "shownId", "slow-broad-2");
        step(s.view, "advance", "broad-3");
    }

    // Pairs of several lists must not take each other's turns until none is left.
    function test_chainedPairsLoseNone() {
        const s = start(["tall-a", "tall-b", "tall-c"]);
        tryVerify(function() { return seen(s.view) === "tall-a+tall-b"; });
        s.feed.photos = list(["tall-b", "tall-c"]);
        step(s.view, "advance", "tall-c");
        step(s.view, "advance", "tall-b+tall-c");
        s.feed.photos = list(["tall-a", "tall-b", "tall-c", "broad-1", "broad-2"]);
        const all = [];
        for (let i = 0; i < 6; i++) {
            const before = seen(s.view);
            s.view.advance();
            tryVerify(function() { return seen(s.view) !== before; });
            all.push(seen(s.view));
        }
        verify(all.join(" ").includes("tall-c"), all.join(" "));
    }

    // After a removed photo, too, the end is where all that follow stand beside others.
    function test_asksForMoreAfterARemovedPhoto() {
        const s = start(["broad-0", "broad-1", "tall-2", "tall-3"]);
        tryCompare(s.view, "shownId", "broad-0");
        step(s.view, "advance", "broad-1");
        compare(s.feed.ends, 0);
        s.feed.drop("broad-1");
        tryVerify(function() { return seen(s.view) === "tall-2+tall-3"; });
        compare(s.feed.ends, 1);
    }

    // A new list forgets what was told of an edited photo: asked anew for the second one, too.
    function test_secondIsAskedAnew() {
        const feed = createTemporaryObject(tellingFeeds, test);
        feed.photos = list(["tall-1", "tall-2"]);
        feed.infos = { "tall-1": { taken: "", place: "A", people: [] }, "tall-2": { taken: "", place: "B", people: [] } };
        const view = createTemporaryObject(views, test, { feed: feed });
        const settings = createTemporaryObject(configs, test);
        const actions = createTemporaryObject(actionSets, test, { feed: feed, settings: settings });
        actions.view = view;
        made = [actions, view];
        tryVerify(function() { return actions.partnerInfo !== null; });
        feed.askedAbout = [];
        feed.infos = { "tall-1": feed.infos["tall-1"] };
        compare(feed.askedAbout, ["tall-2"]);
    }

    // Where nobody sees the area, e.g. a closed panel popup, there is one photo at a time.
    function test_unseenAreaNoPair() {
        const s = start(["tall-1", "tall-2", "broad-3"], { isAreaSeen: false });
        tryCompare(s.view, "shownId", "tall-1");
        compare(s.view.partnerId, "");
        step(s.view, "advance", "tall-2");
        // Seen again: the next change may pair.
        s.view.isAreaSeen = true;
        compare(seen(s.view), "tall-2");
        step(s.view, "advance", "broad-3");
        step(s.view, "advance", "tall-1+tall-2");
    }

    // ---- A list begun anew at its end ----

    function change(query) {
        const request = new XMLHttpRequest();
        request.open("GET", server + "/api/change?" + query);
        request.send();
        tryCompare(request, "readyState", XMLHttpRequest.DONE);
    }

    function test_listBegunAnewKeepsWhatIsSeen_data() {
        return [{ tag: "two", width: wide, count: 2 }, { tag: "one", width: narrow, count: 1 }];
    }

    // What is seen has left the source, but not the server: it stays until its turn is over.
    function test_listBegunAnewKeepsWhatIsSeen(data) {
        change("");
        const feed = createTemporaryObject(shuffledFeeds, test);
        tryVerify(function() { return feed.photos.length === 2; });
        const view = createTemporaryObject(views, test, { feed: feed, width: data.width });
        made = [view, feed];
        tryVerify(function() { return seen(view).split("+").length === data.count && !feed.loading; });
        feed.refresh();

        const spy = createTemporaryObject(spies, test, { target: feed, signalName: "refreshed" });
        const next = data.count === 2 ? view.shownId : feed.photos[1].id;
        change("removed=" + next);
        // The end: the pair again, or the last one.
        data.count === 2 ? view.advance() : view.showPhoto(next);
        tryVerify(function() { return view.shownId === next; });
        const before = seen(view);
        tryCompare(spy, "count", 1);
        compare(seen(view), before);
        change("");
    }

    // ---- What Immich tells of the shape ----

    function read(how) {
        const got = { done: false, photos: null };
        how(function(err, result) {
            got.photos = result && (result.photos || result);
            got.done = true;
        });
        tryCompare(got, "done", true);
        return got.photos;
    }

    function shapes(photos) {
        return photos.map(function(p) { return p.shape ? p.shape.width + "x" + p.shape.height : "?"; });
    }

    // v2 has the numbers of the file, v4 `width` and `height`; both as the photo is seen.
    function test_listsTellTheShape_data() {
        return [{ tag: "v2" }, { tag: "v3" }, { tag: "v4" }];
    }

    function test_listsTellTheShape(data) {
        const at = "http://127.0.0.1:18283/" + data.tag;
        const expected = ["6x12", "12x6", "6x12"];
        compare(shapes(read(function(done) {
            API.searchPage(at, "key", { personIds: ["models"] }, 10, null, done);
        })), expected);
        compare(shapes(read(function(done) {
            API.searchRandom(at, "key", { personIds: ["models"] }, 10, done);
        })), expected);
        if (data.tag === "v2") {
            compare(shapes(read(function(done) { API.readAlbum(at, "key", "posed", done); })), expected);
        }
        const got = read(function(done) { API.readPhoto(at, "key", "turned-c", API.Faces.SKIP, done); });
        compare([got.info.shape.width, got.info.shape.height], [6, 12]);
    }
}
