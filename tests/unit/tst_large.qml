import QtQuick
import QtTest
import "../../contents/ui"
import "../../contents/ui/Kante"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API
import "../../contents/ui/PictureFormat.js" as Pictures

// The large view of a photo: what opens it, its keys, its strip and its window.
TestCase {
    id: test
    name: "Large"
    when: windowShown
    width: 800
    height: 600
    visible: true

    // Units of the stubs
    readonly property int unit: 18

    Component {
        id: configs
        QtObject {
            property var hiddenPhotos: []
            property bool showDateAndPlace: true
            property bool showPeople: true
        }
    }
    Component { id: feeds; PhotoFeed {} }
    Component { id: fakeFeeds; FakeFeed {} }
    Component { id: slideshows; SlideshowView { width: 200; height: 150; intervalSeconds: 3600 } }
    Component { id: dailies; DailyPhotoView { width: 200; height: 150 } }
    Component { id: actionSets; PhotoActions {} }
    Component { id: menus; PhotoMenu {} }
    Component { id: controlSets; PhotoControls { width: 360; height: 270 } }
    Component { id: larges; LargePhoto { anchors.fill: parent; focus: true } }
    // As WidgetState: what is wrong, here with what the feed says.
    Component {
        id: states
        QtObject {
            property var feed
            property string error: feed.error || feed.photoError
            property int status: WidgetState.Status.READY
            property int retries: 0
            function retry() {
                retries++;
            }
        }
    }
    Component { id: strips; PhotoStrip { width: 800 } }
    Component { id: windows; LargeWindow {} }
    Component { id: spies; SignalSpy {} }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        return (count === 1 ? one : many).replace("%1", count);
    }

    // Views go first: what they look at must still be there.
    property var views: []

    function cleanup() {
        views.forEach(function(v) {
            if (v) {
                v.destroy();
            }
        });
        views = [];
        wait(0);
        change("");
        Pictures.webp.isReadable = null;
    }

    function keep(view) {
        views.unshift(view);
        return view;
    }

    function change(query) {
        const xhr = new XMLHttpRequest();
        xhr.open("GET", "http://127.0.0.1:18283/v4/api/change?" + query, false);
        xhr.send();
    }

    // Actions over a view over this feed.
    function setUp(feed, viewType, settings) {
        const view = keep(createTemporaryObject(viewType || slideshows, test, viewType === dailies
            ? { feed: feed, widgetId: "large" + Math.random(), sourceId: feed.listSource }
            : { feed: feed }));
        const actions = createTemporaryObject(actionSets, test,
                                              { feed: feed, settings: settings, view: view });
        tryVerify(function() { return view.shownId !== ""; });
        return { feed: feed, view: view, settings: settings, actions: actions };
    }

    // Photos by hand.
    function listed(ids, viewType) {
        const settings = createTemporaryObject(configs, test);
        const feed = createTemporaryObject(fakeFeeds, test);
        const all = ids.map(function(id) { return { id: id }; });
        feed.hidden = Qt.binding(function() { return settings.hiddenPhotos; });
        feed.photos = Qt.binding(function() {
            return all.filter(function(p) { return !settings.hiddenPhotos.includes(p.id); });
        });
        return setUp(feed, viewType, settings);
    }

    // The real feed: favorite-0000 and on, so the heart can be changed.
    function connected() {
        const settings = createTemporaryObject(configs, test);
        const feed = createTemporaryObject(feeds, test, {
            serverUrl: "http://127.0.0.1:18283/v4", apiKey: "key", kind: "favorites", count: 5
        });
        feed.hidden = Qt.binding(function() { return settings.hiddenPhotos; });
        tryVerify(function() { return feed.photos.length === 5; });
        return setUp(feed, slideshows, settings);
    }

    function openLarge(s) {
        s.state = createTemporaryObject(states, test, { feed: s.feed });
        const large = keep(createTemporaryObject(larges, test,
                                                 { actions: s.actions, feed: s.feed, widgetState: s.state }));
        large.forceActiveFocus();
        verify(waitForRendering(large));
        s.closes = createTemporaryObject(spies, test, { target: large, signalName: "closeRequested" });
        return large;
    }

    function controlsFor(s, size) {
        const controls = keep(createTemporaryObject(controlSets, test,
            Object.assign({ actions: s.actions }, size || {})));
        verify(waitForRendering(controls));
        s.opened = createTemporaryObject(spies, test, { target: s.actions, signalName: "largeRequested" });
        return controls;
    }

    function tap(item) {
        const touch = touchEvent(item);
        touch.press(0, item).commit();
        touch.release(0, item).commit();
    }

    // ---- What opens it ----

    function test_leftClickOnly() {
        const s = listed(["one", "two"]);
        const controls = controlsFor(s);
        mouseClick(controls, 180, 40, Qt.RightButton);
        mouseClick(controls, 180, 40, Qt.MiddleButton);
        compare(s.opened.count, 0);
        mouseClick(controls, 180, 40);
        compare(s.opened.count, 1);
    }

    function test_buttonsDoNotOpen() {
        const s = listed(["one", "two"]);
        const controls = controlsFor(s);
        mouseMove(controls, 180, 40);
        mouseClick(findChild(controls, "next"));
        tryCompare(s.view, "shownId", "two");
        compare(s.opened.count, 0);
        mouseClick(findChild(controls, "large"));
        compare(s.opened.count, 1);
    }

    // A drag moves the widget or its desktop; it is no click.
    function test_dragDoesNotOpen() {
        const s = listed(["one"]);
        const controls = controlsFor(s);
        mouseDrag(controls, 100, 40, 120, 80);
        compare(s.opened.count, 0);
    }

    function test_firstTouchShowsBar() {
        const s = listed(["one", "two"]);
        const controls = controlsFor(s);
        mouseMove(test, test.width - 1, test.height - 1);
        const bar = findChild(controls, "next").parent.parent;
        tryCompare(bar, "opacity", 0);

        // On an unseen button, too.
        tap(findChild(controls, "next"));
        compare(s.opened.count, 0);
        compare(s.view.shownId, "one");
        verify(bar.isShown);
        tryCompare(bar, "opacity", 1);

        tap(controls);
        compare(s.opened.count, 1);
    }

    // A finger rests for many frames. Qt then makes up a hover at that spot, which must not take
    // the tap away.
    function test_restingFinger() {
        const s = listed(["one", "two"]);
        const controls = controlsFor(s);
        mouseMove(test, test.width - 1, test.height - 1);
        const next = findChild(controls, "next");
        const bar = next.parent.parent;
        tryCompare(bar, "isShown", false);
        verify(waitForRendering(controls));

        const touch = touchEvent(controls);
        touch.press(0, next).commit();
        for (let frame = 0; frame < 3; frame++) {
            verify(waitForRendering(controls));
        }
        touch.release(0, next).commit();
        verify(bar.isShown);
        compare(s.view.shownId, "one");
        compare(s.opened.count, 0);

        // The finger is gone: so is the bar, after its while.
        bar.revealTime = 100;
        bar.reveal();
        tryCompare(bar, "isShown", false);
    }

    function test_restingFingerOnPhoto() {
        const s = listed(["one", "two"]);
        const controls = controlsFor(s);
        mouseMove(test, test.width - 1, test.height - 1);
        const bar = findChild(controls, "next").parent.parent;
        tryCompare(bar, "isShown", false);
        verify(waitForRendering(controls));

        const touch = touchEvent(controls);
        touch.press(0, controls, 180, 60).commit();
        for (let frame = 0; frame < 3; frame++) {
            verify(waitForRendering(controls));
        }
        touch.release(0, controls, 180, 60).commit();
        compare(s.opened.count, 0);
        verify(bar.isShown);
    }

    function test_smallTouchOpensAtOnce() {
        const s = listed(["one"]);
        const controls = controlsFor(s, { width: 100, height: 80, detail: "photo" });
        tap(controls);
        compare(s.opened.count, 1);
    }

    function test_nothingToOpen() {
        const s = listed(["one"]);
        const controls = controlsFor(s);
        controls.covered = true;
        mouseClick(controls, 180, 40);
        compare(s.opened.count, 0);
    }

    function test_menuEntry() {
        const s = listed(["one"]);
        const menu = createTemporaryObject(menus, test, { actions: s.actions });
        const spy = createTemporaryObject(spies, test, { target: s.actions, signalName: "largeRequested" });
        compare(menu.entries[0].text, "View large");
        verify(menu.entries[0].visible);
        menu.entries[0].trigger();
        compare(spy.count, 1);
    }

    // "Large" is the first to go in a narrow widget.
    function test_narrowBar_data() {
        return [{ tag: "all five", room: 208, large: true, favorite: true },
                { tag: "four", room: 207, large: false, favorite: true },
                { tag: "three", room: 160, large: false, favorite: false }];
    }

    function test_narrowBar(data) {
        const s = listed(["one", "two"]);
        const controls = controlsFor(s);
        const bar = findChild(controls, "next").parent.parent;
        bar.room = data.room;
        compare(findChild(controls, "large").visible, data.large);
        compare(findChild(controls, "favorite").visible, data.favorite);
    }

    // ---- Keys ----

    function test_browseKeys() {
        const s = connected();
        openLarge(s);
        keyClick(Qt.Key_Right);
        tryCompare(s.view, "shownId", "favorite-0001");
        keyClick(Qt.Key_Left);
        tryCompare(s.view, "shownId", "favorite-0000");
        keyClick(Qt.Key_Space);
        compare(s.view.paused, true);
        keyClick(Qt.Key_Space);
        compare(s.view.paused, false);
        keyClick(Qt.Key_Escape);
        compare(s.closes.count, 1);
    }

    function test_heartAndHideKeys() {
        const s = connected();
        const large = openLarge(s);
        tryVerify(function() { return s.actions.isFavorite; });
        keyClick(Qt.Key_H);
        compare(s.actions.isFavorite, false);

        keyClick(Qt.Key_Delete);
        compare(s.settings.hiddenPhotos.length, 1);
        tryCompare(s.view, "shownId", "favorite-0001");
        const undo = findChild(large, "noticeButton");
        verify(undo.visible);
        compare(undo.text, "Undo");
        mouseClick(undo);
        tryCompare(s.view, "shownId", "favorite-0000");
        compare(s.settings.hiddenPhotos.length, 0);
        compare(s.closes.count, 0);
    }

    // With Ctrl they belong to others, e.g. a shortcut of the desktop.
    function test_modifiedKeys() {
        const s = listed(["one", "two"]);
        openLarge(s);
        keyClick(Qt.Key_Right, Qt.ControlModifier);
        keyClick(Qt.Key_Delete, Qt.ControlModifier);
        wait(100);
        compare(s.view.shownId, "one");
        compare(s.settings.hiddenPhotos.length, 0);
    }

    function test_tabThroughButtons() {
        const s = listed(["one", "two", "three"]);
        const large = openLarge(s);
        const reached = [];
        for (let i = 0; i < 12; i++) {
            keyClick(Qt.Key_Tab);
            const item = large.Window.window.activeFocusItem;
            reached.push(item.objectName || item.Accessible.name);
            verify(item.Accessible.name !== "");
        }
        for (const name of ["back", "pause", "next", "favorite", "close", "Photo 1 of 3", "Photo 3 of 3"]) {
            verify(reached.includes(name), name + " not in " + reached.join());
        }
        verify(!reached.includes("large"));
        // The buttons come before the strip.
        compare(reached[0], "back");
    }

    function test_keysOnButtons() {
        const s = listed(["one", "two", "three"]);
        const large = openLarge(s);
        findChild(large, "next").forceActiveFocus(Qt.TabFocusReason);
        // Space presses the button; it does not pause.
        keyClick(Qt.Key_Space);
        tryCompare(s.view, "shownId", "two");
        keyClick(Qt.Key_Return);
        tryCompare(s.view, "shownId", "three");
        compare(s.view.paused, false);

        findChild(large, "close").forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        // Kante presses an own button with a short animation.
        tryCompare(s.closes, "count", 1);
    }

    // ---- One state with the widget ----

    function test_sameViewNoSecondLoad() {
        const s = listed(["one", "two"]);
        const large = openLarge(s);
        const picture = findChild(large, "largePhoto");
        compare(picture.source.toString(), s.view.shownSource.toString());
        compare(picture.fillMode, Image.PreserveAspectFit);
        compare(s.feed.asked.length, 1);

        keyClick(Qt.Key_Right);
        tryCompare(s.view, "shownId", "two");
        compare(picture.source.toString(), s.view.shownSource.toString());
        compare(s.feed.asked.length, 2);
    }

    function test_slideshowGoesOn() {
        const s = listed(["one", "two"]);
        s.view.intervalSeconds = 1;
        openLarge(s);
        compare(s.view.paused, false);
        tryCompare(s.view, "shownId", "two", 3000);
    }

    function test_photoOfTheDay() {
        const s = listed(["one", "two"], dailies);
        const large = openLarge(s);
        const id = s.view.shownId;
        verify(!findChild(large, "strip").visible);
        verify(!findChild(large, "next").visible);
        verify(findChild(large, "favorite").visible);
        keyClick(Qt.Key_Right);
        keyClick(Qt.Key_Space);
        wait(100);
        compare(s.view.shownId, id);
        compare(s.feed.askedSmall.length, 0);
    }

    // Why there is no photo is said, not shown by closing or by a black screen.
    function test_hideLastSays() {
        const s = listed(["one"]);
        const large = openLarge(s);
        const note = findChild(large, "notice");
        const message = findChild(large, "message");
        note.duration = 300;
        keyClick(Qt.Key_Delete);
        s.state.error = Errors.ErrorKind.ALL_HIDDEN;
        // "Undo" first.
        verify(!message.visible);
        tryCompare(message, "visible", true);
        verify(message.covers);

        mouseClick(findChild(large, "button"));
        tryCompare(s.view, "shownId", "one");
        compare(s.closes.count, 0);
    }

    // The server goes away, then the photo: the message of the widget, not a black screen.
    function test_outageWithoutPhoto() {
        const s = listed(["one", "two", "three"]);
        const large = openLarge(s);
        s.feed.server = "http://127.0.0.1:9";
        keyClick(Qt.Key_Delete);
        tryCompare(s.feed, "photoError", Errors.ErrorKind.UNREACHABLE);
        findChild(large, "notice").visible = false;

        const heading = findChild(large, "heading");
        tryCompare(heading, "visible", true);
        // It stays, and so does the way out.
        large.idleTime = 100;
        large.wake();
        wait(500);
        verify(large.isAwake);
        tryCompare(findChild(large, "closer"), "opacity", 1);

        mouseClick(findChild(large, "button"));
        compare(s.state.retries, 1);
    }

    // The photo stays when only the next one does not come: the note of the widget.
    function test_outageKeepsPhoto() {
        const s = listed(["one", "two"]);
        const large = openLarge(s);
        s.feed.server = "http://127.0.0.1:9";
        keyClick(Qt.Key_Right);
        tryCompare(s.feed, "photoError", Errors.ErrorKind.UNREACHABLE);
        const note = findChild(large, "cornerNote");
        verify(note.visible);
        compare(s.view.shownId, "one");

        // The rest leaves, the way out stays beside the note and takes a click.
        doze(large);
        verify(note.visible);
        tryCompare(findChild(large, "closer"), "opacity", 1);
        mouseClick(findChild(large, "close"));
        compare(s.closes.count, 1);
    }

    function test_messageOpensSettings() {
        const s = listed(["one"]);
        const large = openLarge(s);
        const asked = createTemporaryObject(spies, test, { target: s.actions, signalName: "settingsRequested" });
        s.state.error = Errors.ErrorKind.KEY;
        const message = findChild(large, "message");
        verify(message.covers);
        // As on the widget, the buttons of the photo make way.
        verify(!findChild(large, "favorite").visible);

        mouseClick(findChild(large, "button"));
        compare(asked.count, 1);
        compare(s.closes.count, 1);
    }

    // ---- What leaves while nothing moves ----

    // Sends the view to sleep and waits for its state, not for a time: the buttons are unseen
    // before they fade in, too. From then on whatever wakes it stays awake.
    function doze(large) {
        large.idleTime = 1;
        large.wake();
        tryCompare(large, "isAwake", false);
        tryCompare(findChild(large, "chrome"), "opacity", 0);
        large.idleTime = 60000;
    }

    function test_fades() {
        const s = listed(["one", "two", "three"]);
        const large = openLarge(s);
        const chrome = findChild(large, "chrome");
        const sleeper = findChild(large, "sleeper");
        verify(large.isAwake);
        compare(large.idleTime, 3000);
        doze(large);
        verify(sleeper.visible);
        compare(sleeper.cursorShape, Qt.BlankCursor);

        mouseMove(large, 100, 100);
        verify(large.isAwake);
        tryCompare(chrome, "opacity", 1);
        verify(!sleeper.visible);

        doze(large);
        keyClick(Qt.Key_Shift);
        verify(large.isAwake);
    }

    // What nobody sees must not be pressed.
    function test_touchWhileFaded() {
        const s = listed(["one", "two"]);
        const large = openLarge(s);
        doze(large);
        tap(findChild(large, "close"));
        compare(s.closes.count, 0);
        verify(large.isAwake);
        verify(waitForRendering(large));
        tap(findChild(large, "close"));
        compare(s.closes.count, 1);
    }

    function test_keyboardFocusStays() {
        const s = listed(["one", "two"]);
        const large = openLarge(s);
        large.idleTime = 100;
        keyClick(Qt.Key_Tab);
        wait(300);
        verify(large.isAwake);
    }

    // ---- The strip ----

    function numbered(count) {
        const ids = [];
        for (let i = 0; i < count; i++) {
            ids.push("photo-" + i);
        }
        return ids;
    }

    function tiles(strip) {
        const found = [];
        function collect(item) {
            if (item.pictureId !== undefined) {
                found.push(item);
            }
            for (const child of item.children) {
                collect(child);
            }
        }
        collect(strip);
        return found;
    }

    function ids(strip) {
        return tiles(strip).map(function(t) { return t.pictureId; });
    }

    // The frames stand out on the dark ground, whatever the theme's accent, and show in full.
    function test_stripFrames() {
        const s = listed(["one", "two", "three"]);
        const large = openLarge(s);
        const strip = findChild(large, "strip");
        tryVerify(function() { return tiles(strip).length === 3; });
        const current = tiles(strip)[0];
        const other = tiles(strip)[1];

        function stands(tile) {
            const frame = tile.background.border;
            verify(KanteStyle.contrastOf(frame.color, KanteStyle.stageColor) >= 3, "" + frame.color);
            // Under the picture it would not show.
            verify(tile.padding >= frame.width);
            return frame;
        }
        verify(stands(current).width > 0);
        compare(other.background.border.width, 0);

        other.forceActiveFocus(Qt.TabFocusReason);
        const focused = stands(other);
        verify(focused.width > 0);
        // Not to be mistaken for the one on screen.
        verify(!Qt.colorEqual(focused.color, current.background.border.color));
    }

    function test_stripAsksForSeenOnly() {
        const s = listed(numbered(40));
        const large = openLarge(s);
        const strip = findChild(large, "strip");
        // 800 wide: eight tiles
        compare(strip.shown, 8);
        tryVerify(function() { return s.feed.askedSmall.length === 8; });
        compare(ids(strip), numbered(8));

        // Far into the list: the photo on screen is in the middle, nothing between is asked for.
        s.actions.show("photo-20");
        tryCompare(s.view, "shownId", "photo-20");
        tryVerify(function() { return s.feed.askedSmall.length === 16; });
        compare(ids(strip), numbered(24).slice(16));

        // One step on, one new tile.
        s.actions.next();
        tryCompare(s.view, "shownId", "photo-21");
        tryVerify(function() { return s.feed.askedSmall.length === 17; });
        compare(ids(strip), numbered(25).slice(17));
    }

    // Answers only when the test says so.
    Component {
        id: slowFeeds
        QtObject {
            property var photos: []
            property var waiting: []
            signal photoDue()
            function loadSmall(id, callback) {
                waiting.push(callback);
            }
        }
    }

    function test_stripSixAtATime() {
        const slow = createTemporaryObject(slowFeeds, test,
            { photos: numbered(40).map(function(id) { return { id: id }; }) });
        const strip = keep(createTemporaryObject(strips, test, { feed: slow }));
        tryCompare(slow.waiting, "length", 6);
        wait(100);
        compare(slow.waiting.length, 6);
        slow.waiting.shift()(null, "data:,");
        tryCompare(slow.waiting, "length", 6);
    }

    // Small pictures that did not come, as long as the server is away
    Component {
        id: awayFeeds
        QtObject {
            property var photos: []
            property bool isAway: true
            property int asks: 0
            signal photoDue()
            function loadSmall(id, callback) {
                asks++;
                // One pixel
                callback(isAway ? { kind: "unreachable" } : null, isAway ? null : "data:image/png;base64,"
                    + "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNoaGgAAAMEAYFL09IQAAAAAElFTkSuQmCC");
            }
        }
    }

    function test_stripAsksAgain_data() {
        // The next photo on screen, or the list being back after an outage
        return [{ tag: "next photo" }, { tag: "back" }];
    }

    function test_stripAsksAgain(data) {
        const feed = createTemporaryObject(awayFeeds, test,
            { photos: numbered(3).map(function(id) { return { id: id }; }) });
        // Not in `views`: it goes at the end of the test, before its feed.
        const strip = createTemporaryObject(strips, test, { feed: feed });
        strip.currentId = "photo-0";
        tryCompare(feed, "asks", 3);
        // No answer asks again by itself.
        wait(100);
        compare(feed.asks, 3);

        feed.isAway = false;
        if (data.tag === "back") {
            feed.photoDue();
        } else {
            strip.currentId = "photo-1";
        }
        tryCompare(feed, "asks", 6);
        verify(tiles(strip).every(function(t) { return t.uri !== ""; }));
        // Before its feed goes.
        strip.destroy();
        wait(0);
    }

    // An outage nothing else noticed, e.g. in a pause with every large photo there already.
    function test_stripTriesByItself() {
        const feed = createTemporaryObject(awayFeeds, test,
            { photos: numbered(3).map(function(id) { return { id: id }; }) });
        const strip = createTemporaryObject(strips, test, { feed: feed });
        compare(strip.askEvery, 30000);
        strip.askEvery = 100;
        tryVerify(function() { return feed.asks >= 3; });

        feed.isAway = false;
        tryVerify(function() {
            return tiles(strip).length === 3 && tiles(strip).every(function(t) { return t.uri !== ""; });
        });

        // All are there: nothing is asked for any more.
        const asked = feed.asks;
        wait(300);
        compare(feed.asks, asked);
        strip.destroy();
        wait(0);
    }

    // Tiles ask a moment after they are made; by then the strip can have made them anew.
    function test_stripTileGoneBeforeAsking() {
        const feed = createTemporaryObject(awayFeeds, test,
            { photos: numbered(3).map(function(id) { return { id: id }; }) });
        failOnWarning(/ReferenceError|TypeError/);
        const strip = createTemporaryObject(strips, test, { feed: feed });
        compare(tiles(strip).length, 3);
        strip.width = 0;
        wait(50);
        compare(feed.asks, 0);
        strip.destroy();
        wait(0);
    }

    // A server that takes the request and never answers must not hold the strip.
    function test_smallPictureDeadline() {
        const feed = createTemporaryObject(feeds, test, {
            serverUrl: "http://127.0.0.1:18283/silent", apiKey: "key", patience: 300
        });
        const got = { err: null };
        feed.loadSmall("own", function(err) { got.err = err; });
        tryVerify(function() { return got.err !== null; }, 1500);
        compare(got.err.kind, Errors.ErrorKind.UNREACHABLE);
        compare(got.err.detail, Errors.LogDetail.TIMEOUT);
    }

    function test_stripClickJumps() {
        const s = listed(numbered(5));
        const large = openLarge(s);
        const strip = findChild(large, "strip");
        const last = tiles(strip)[4];
        verify(tiles(strip)[0].isCurrent);
        mouseClick(last);
        tryCompare(s.view, "shownId", "photo-4");
        verify(last.isCurrent);
        compare(last.Accessible.name, "Photo 5 of 5");
        // At the end of the list, as a turn would.
        compare(s.feed.ends, 1);
    }

    // The paths the server was asked for.
    function requests() {
        const got = { paths: null };
        API._json("http://127.0.0.1:18283/v4", "", "requests", null, function(err, paths) { got.paths = paths; });
        tryVerify(function() { return got.paths !== null; });
        return got.paths;
    }

    // The sizes of one photo asked for since then.
    function sizesSince(count, id) {
        return requests().slice(count).filter(function(p) { return p.includes("/" + id + "/"); })
            .map(function(p) { return p.split("size=")[1]; });
    }

    function test_smallPictures_data() {
        return [
            { tag: "with WebP", isReadable: true, sizes: ["thumbnail"] },
            { tag: "without", isReadable: false, sizes: ["thumbnail", "preview"] }
        ];
    }

    function test_smallPictures(data) {
        Pictures.webp.isReadable = data.isReadable;
        const feed = createTemporaryObject(feeds, test, {
            serverUrl: "http://127.0.0.1:18283/v4", apiKey: "key", kind: "favorites", count: 3
        });
        tryVerify(function() { return feed.photos.length === 3; });

        const before = requests().length;
        const strip = keep(createTemporaryObject(strips, test, { feed: feed }));
        tryVerify(function() {
            return tiles(strip).length === 3 && tiles(strip).every(function(t) { return t.uri !== ""; });
        });
        compare(sizesSince(before, "favorite-0001"), data.sizes);
    }

    // It only leaves its tile without: nothing for the log, nothing to tell.
    function test_missingSmallIsQuiet() {
        const feed = createTemporaryObject(feeds, test, {
            serverUrl: "http://127.0.0.1:18283/v4", apiKey: "key", kind: "favorites", count: 3
        });
        tryVerify(function() { return feed.photos.length === 3; });
        failOnWarning(/Immich Photo Widget/);
        for (const id of ["missing-one", "failing-two"]) {
            const got = { err: null };
            feed.loadSmall(id, function(err) { got.err = err; });
            tryVerify(function() { return got.err !== null; });
        }
        compare(feed.error, "");
        compare(feed.photoError, "");
    }

    // ---- The window ----

    function test_window() {
        const s = listed(["one", "two"]);
        const state = createTemporaryObject(states, test, { feed: s.feed });
        const window = createTemporaryObject(windows, test,
                                             { actions: s.actions, feed: s.feed, widgetState: state });
        const content = findChild(window, "content");
        verify(!window.visible);
        compare(content.item, null);
        compare(window.title, "Photo");
        verify(window.flags & Qt.FramelessWindowHint);
        compare(window.transientParent, null);

        window.open(test);
        verify(window.visible);
        compare(window.visibility, Window.FullScreen);
        const large = content.item;
        verify(large !== null);
        // Once per widget: opening again changes nothing.
        window.open(test);
        compare(content.item, large);

        large.closeRequested();
        tryCompare(window, "visible", false);
        tryCompare(content, "item", null);
        compare(s.view.shownId, "one");

        window.open(test);
        verify(content.item !== null);
        window.close();
    }
}
