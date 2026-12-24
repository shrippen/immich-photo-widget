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
        DBus.SessionBus.lockScreen(false);
        verify(!rest.isResting);
    }

    // E.g. Plasma restarted behind the lock screen.
    function test_lockedBefore() {
        DBus.SessionBus.isScreenLocked = true;
        tryCompare(make(), "isResting", true);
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

    // The other reasons go on working.
    function test_missingModule() {
        const rest = make();
        const loader = findChild(rest, "coverWatch");
        loader.source = Qt.resolvedUrl("MissingModule.qml");
        compare(loader.status, Loader.Error);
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
        s.feed.isResting = true;
        const asked = s.feed.asked.length;
        wait(1500);
        compare(s.view.shownId, "a");
        compare(s.feed.asked.length, asked);
        verify(!s.view.paused);

        // The next turn comes after the usual time, one only.
        s.feed.isResting = false;
        wait(500);
        compare(s.view.shownId, "a");
        tryCompare(s.view, "shownId", "b");
    }

    function test_nextWhileResting() {
        const s = slideshow();
        s.feed.isResting = true;
        s.view.advance();
        tryCompare(s.view, "shownId", "b");
        // That turn does not start the clock again.
        wait(1500);
        compare(s.view.shownId, "b");
    }

    function test_pauseStays() {
        const s = slideshow();
        s.view.togglePause();
        s.feed.isResting = true;
        verify(s.view.paused);
        s.feed.isResting = false;
        verify(s.view.paused);
        wait(1500);
        compare(s.view.shownId, "a");
    }

    function test_dailyCatchesUp() {
        const feed = createTemporaryObject(fakes, test);
        feed.list(["a", "b"]);
        const id = "rest" + Date.now();
        const view = createTemporaryObject(dailies, test, { feed: feed, widgetId: id, sourceId: "recent" });
        tryVerify(function() { return view.shownId !== ""; });
        const other = view.shownId === "a" ? "b" : "a";

        // As after a new day: the photo to show is another one.
        feed.isResting = true;
        Store.save(id, "recent", view._day, other);
        verify(view.shownId !== other);
        feed.isResting = false;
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
        feed.isResting = true;
        refreshNow(feed);
        refreshNow(feed);
        verify(!feed.loading);
        compare(spy.count, 0);

        feed.isResting = false;
        tryCompare(spy, "count", 1);
        wait(100);
        compare(spy.count, 1);
    }

    function test_nothingDue() {
        const feed = connected();
        feed.isResting = true;
        feed.isResting = false;
        verify(!feed.loading);
    }

    function test_retryWaits() {
        const feed = createTemporaryObject(feeds, test, {
            serverUrl: "http://127.0.0.1:1", apiKey: "key"
        });
        tryVerify(function() { return isWaiting(feed); });
        feed.isResting = true;
        tryVerify(function() { return !isWaiting(feed); });
        wait(100);
        verify(!feed.loading);
        verify(!isWaiting(feed));

        feed.isResting = false;
        verify(feed.loading);
    }
}
