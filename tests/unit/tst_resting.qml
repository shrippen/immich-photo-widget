import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/DailyStore.js" as Store

// Nobody looks: the screen is locked, a full screen window is active, or the computer runs on its
// battery. Then the slideshow holds and nothing new is asked for.
FeedCase {
    id: test
    name: "Resting"
    when: windowShown
    width: 200
    height: 150
    visible: true

    Component {
        id: configs
        QtObject {
            property bool pauseOnBattery: false
            property string viewMode: "slideshow"
        }
    }
    Component { id: windows; QtObject { property bool active: false } }
    Component { id: rests; RestWatch {} }
    Component { id: fakes; FakeFeed {} }
    Component { id: feeds; PhotoFeed { firstRetry: 200 } }
    Component { id: spies; SignalSpy {} }
    Component { id: slideshows; SlideshowView { anchors.fill: parent; intervalSeconds: 1 } }
    Component { id: dailies; DailyPhotoView { anchors.fill: parent } }

    function init() {
        DBus.SessionBus.reset();
        DBus.UPower.reset();
    }

    function make(settings) {
        const rest = createTemporaryObject(rests, test, {
            settings: createTemporaryObject(configs, test, settings || {}),
            ownWindow: createTemporaryObject(windows, test),
            screenGeometry: Qt.rect(1920, 0, 2560, 1440)
        });
        verify(rest);
        return rest;
    }

    // The windows of the task manager, as the widget sees them.
    function tasksOf(rest) {
        return findChild(findChild(rest, "coverWatch").item, "tasks");
    }

    function test_nothingRests() {
        const rest = make();
        wait(50);
        verify(!rest.isResting);
    }

    function test_lockedScreen() {
        const rest = make();
        DBus.SessionBus.lockScreen(true);
        verify(rest.isResting);
        verify(rest.isUnwatched);
        DBus.SessionBus.lockScreen(false);
        verify(!rest.isResting);
    }

    // E.g. Plasma restarted behind the lock screen.
    // As over D-Bus, the answer comes later; before Plasma 6.4 it is wrapped, too.
    function test_lockedBefore_data() {
        return [{ tag: "at once", atOnce: true }, { tag: "later, wrapped", atOnce: false }];
    }

    function test_lockedBefore(data) {
        DBus.SessionBus.isScreenLocked = true;
        DBus.SessionBus.isAtOnce = data.atOnce;
        DBus.SessionBus.isBoolWrapped = !data.atOnce;
        const replies = DBus.SessionBus.replies;
        tryCompare(make(), "isResting", true);
        // Nothing keeps the answer.
        tryCompare(DBus.SessionBus, "replies", replies);
    }

    function test_fullScreen() {
        const rest = make();
        const tasks = tasksOf(rest);
        verify(tasks.filterByScreen);
        compare(tasks.screenGeometry, Qt.rect(1920, 0, 2560, 1440));

        tasks.append({ IsActive: true, IsFullScreen: false });
        tasks.append({ IsActive: false, IsFullScreen: true });
        verify(!rest.isResting);
        tasks.setProperty(1, "IsActive", true);
        verify(rest.isResting);
        tasks.setProperty(1, "IsFullScreen", false);
        verify(!rest.isResting);
        tasks.setProperty(0, "IsFullScreen", true);
        verify(rest.isResting);
        tasks.remove(0);
        verify(!rest.isResting);
    }

    function test_ownLargePhoto() {
        const rest = make();
        rest.ownWindow.active = true;
        tasksOf(rest).append({ IsActive: true, IsFullScreen: true });
        verify(!rest.isResting);
        rest.ownWindow.active = false;
        verify(rest.isResting);
    }

    function test_battery() {
        DBus.UPower.set({ onBattery: true });
        const rest = make();
        wait(50);
        verify(!rest.isResting);

        rest.settings.pauseOnBattery = true;
        tryCompare(rest, "isResting", true);
        // Somebody may well look.
        verify(!rest.isUnwatched);
        DBus.UPower.set({ onBattery: false });
        verify(!rest.isResting);
        DBus.UPower.set({ onBattery: true });
        verify(rest.isResting);
        // The switch shows for the slideshow only.
        rest.settings.viewMode = "daily";
        verify(!rest.isResting);
    }

    function test_reasonsTogether() {
        const rest = make({ pauseOnBattery: true });
        DBus.UPower.set({ onBattery: true });
        DBus.SessionBus.lockScreen(true);
        tasksOf(rest).append({ IsActive: true, IsFullScreen: true });
        tryCompare(rest, "isResting", true);

        DBus.SessionBus.lockScreen(false);
        verify(rest.isResting);
        tasksOf(rest).clear();
        verify(rest.isResting);
        DBus.UPower.set({ onBattery: false });
        verify(!rest.isResting);
    }

    function test_missingServices() {
        DBus.SessionBus.hasScreenSaver = false;
        DBus.SessionBus.isScreenLocked = true;
        DBus.UPower.set({ isThere: false, onBattery: true });
        const rest = make({ pauseOnBattery: true });
        wait(50);
        verify(!rest.isResting);
    }

    // The other reasons go on working, and nothing is written to the log.
    function test_missingModule_data() {
        return [{ tag: "no module", file: "MissingModule.qml" }, { tag: "no type", file: "MissingType.qml" }];
    }

    function test_missingModule(data) {
        const rest = make();
        const watcher = findChild(rest, "coverWatch");
        failOnWarning(/./);
        watcher.source = Qt.resolvedUrl(data.file);
        compare(watcher.item, null);
        verify(!rest.isResting);
        DBus.SessionBus.lockScreen(true);
        verify(rest.isResting);
    }

    function slideshow() {
        const feed = createTemporaryObject(fakes, test);
        feed.list(["a", "b", "c", "d"]);
        const view = createTemporaryObject(slideshows, test, { feed: feed });
        tryCompare(view, "shownId", "a");
        return { feed: feed, view: view };
    }

    function test_slideshowRests() {
        const s = slideshow();
        s.view.isResting = true;
        s.feed.isUnwatched = true;
        const asked = s.feed.asked.length;
        wait(2500);
        compare(s.view.shownId, "a");
        compare(s.feed.asked.length, asked);
        verify(!s.view.paused);

        // A turn came due meanwhile: it is made at once, and only one.
        s.view.isResting = false;
        s.feed.isUnwatched = false;
        tryCompare(s.view, "shownId", "b", 500);
        wait(500);
        compare(s.view.shownId, "b");
    }

    function test_nextWhileResting() {
        const s = slideshow();
        s.view.isResting = true;
        s.view.advance();
        tryCompare(s.view, "shownId", "b");
        // That turn does not start the clock again.
        wait(1500);
        compare(s.view.shownId, "b");
    }

    // Rests shorter than the time of a photo, more often than it: the time goes on.
    function test_shortRests() {
        const s = slideshow();
        s.view.intervalSeconds = 2;
        const end = Date.now() + 9000;
        while (s.view.shownId === "a" && Date.now() < end) {
            wait(1480);
            s.view.isResting = true;
            wait(20);
            s.view.isResting = false;
        }
        tryVerify(function() { return s.view.shownId !== "a"; }, 100);
    }

    function test_pauseStays() {
        const s = slideshow();
        s.view.togglePause();
        s.view.isResting = true;
        verify(s.view.paused);
        s.view.isResting = false;
        verify(s.view.paused);
        wait(1500);
        compare(s.view.shownId, "a");
    }

    // On battery the turn alone is held: what is missing or gone is still looked after.
    function test_heldPhotoLookedAfter() {
        const s = slideshow();
        s.view.isResting = true;
        s.feed.archived = ["a"];
        s.feed.refreshed();
        tryCompare(s.view, "shownId", "b");
    }

    function test_heldPhotoFetched() {
        const feed = createTemporaryObject(fakes, test, { server: "http://127.0.0.1:1" });
        feed.list(["a"]);
        const view = createTemporaryObject(slideshows, test, { feed: feed, isResting: true });
        wait(300);
        compare(view.shownId, "");
        feed.server = server.replace("/v4", "") + "/v4";
        tryCompare(view, "shownId", "a");
    }

    function test_dailyCatchesUp() {
        const feed = createTemporaryObject(fakes, test);
        feed.list(["a", "b"]);
        const id = "rest" + Date.now();
        const view = createTemporaryObject(dailies, test, { feed: feed, widgetId: id, sourceId: "recent" });
        tryVerify(function() { return view.shownId !== ""; });
        const other = view.shownId === "a" ? "b" : "a";

        // As after a new day: the photo to show is another one.
        feed.isUnwatched = true;
        Store.save(id, "recent", view._day, other);
        verify(view.shownId !== other);
        feed.isUnwatched = false;
        tryCompare(view, "shownId", other);
    }

    function connected() {
        const feed = createTemporaryObject(feeds, test, { serverUrl: server, apiKey: "key" });
        tryVerify(function() { return feed.photos.length > 0 && !feed.loading; });
        return feed;
    }

    function test_refreshOnceAfterwards() {
        const feed = connected();
        const spy = createTemporaryObject(spies, test, { target: feed, signalName: "refreshed" });
        feed.isUnwatched = true;
        refreshNow(feed);
        refreshNow(feed);
        verify(!feed.loading);
        compare(spy.count, 0);

        feed.isUnwatched = false;
        tryCompare(spy, "count", 1);
        wait(100);
        compare(spy.count, 1);
    }

    function test_nothingDue() {
        const feed = connected();
        feed.isUnwatched = true;
        feed.isUnwatched = false;
        verify(!feed.loading);
    }

    // How often a path ending so was asked for.
    function asked(end) {
        return requests().filter(function(path) { return path.endsWith(end); }).length;
    }

    // The details of the photo on screen could not be read: the next look waits, too.
    function test_lookAgainWaits() {
        const feed = connected();
        change("forbidden=own");
        feed.lookUp("own");
        tryVerify(function() { return isLookingAgain(feed); });
        change("");

        feed.isUnwatched = true;
        const before = asked("/assets/own");
        lookNow(feed);
        wait(300);
        compare(asked("/assets/own"), before);
        compare(feed.info("own"), null);

        feed.isUnwatched = false;
        tryVerify(function() { return feed.info("own") !== null; });
    }

    function test_retryWaits() {
        const feed = createTemporaryObject(feeds, test, {
            serverUrl: "http://127.0.0.1:1", apiKey: "key"
        });
        tryVerify(function() { return isWaiting(feed); });
        feed.isUnwatched = true;
        tryVerify(function() { return !isWaiting(feed); });
        wait(100);
        verify(!feed.loading);
        verify(!isWaiting(feed));

        feed.isUnwatched = false;
        verify(feed.loading);
    }
}
