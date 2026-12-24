import QtCore
import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/DailyStore.js" as DailyStore
import "../../contents/ui/PhotoStore.js" as Store

// The server or the network is away: the photos shown before go on, also after a restart.
FeedCase {
    id: test
    name: "Offline"
    when: windowShown
    width: 200
    height: 150
    visible: true

    // Longer than the feed waits before it writes.
    readonly property int written: 1300
    // Never the user's own widget.
    property int widgets: 0
    property string widget: ""

    function i18n(text) {
        return text;
    }

    Component { id: feeds; PhotoFeed {} }
    Component { id: slideshows; SlideshowView { anchors.fill: parent; intervalSeconds: 3600 } }
    Component { id: dailies; DailyPhotoView { anchors.fill: parent; widgetId: test.widget; sourceId: feed.chosenSource } }
    Component { id: stores; KeyStore {} }
    Component { id: states; WidgetState {} }
    Component {
        id: configs
        QtObject {
            property string serverUrl: test.server
            property int keyRevision: 1
            property string viewMode: "slideshow"
            property int refreshInterval: 300
            property int photoCount: 30
            property string contentSource: "favorites"
            property string albumId: ""
            property string personId: ""
            property bool shufflePhotos: false
            property bool useAllPhotos: false
            property var hiddenPhotos: []
        }
    }

    function newFeed(changes) {
        return createTemporaryObject(feeds, test,
            Object.assign({ serverUrl: server, apiKey: "key", kind: "favorites", widgetId: widget }, changes));
    }

    function start(changes) {
        const feed = newFeed(changes);
        const view = createTemporaryObject(slideshows, test, { feed: feed });
        return { feed: feed, view: view };
    }

    function next(s) {
        const before = s.view.shownId;
        s.view.advance();
        tryVerify(function() { return s.view.shownId !== before; });
        return s.view.shownId;
    }

    // Shows so many photos and stops the widget, as a shut down does.
    function seen(count, changes) {
        const s = start(changes);
        tryVerify(function() { return s.view.shownId !== ""; });
        const ids = [s.view.shownId];
        while (ids.length < count) {
            ids.push(next(s));
        }
        wait(written);
        s.view.destroy();
        s.feed.destroy();
        wait(0);
        return ids;
    }

    function idsOf(feed) {
        return feed.photos.map(function(p) { return p.id; }).sort().join();
    }

    // A widget of its own for each test.
    function initTestCase() {
        widgets = Date.now() % 1000000;
    }

    function setWidget() {
        widget = "offline-" + ++widgets;
        DBus.SessionBus.reset();
    }

    function test_awayAtStart_data() {
        setWidget();
        return [{ tag: "drop" }, { tag: "503" }];
    }

    function test_awayAtStart(data) {
        setWidget();
        const ids = seen(3);
        change("fail=" + data.tag);
        const s = start();

        tryVerify(function() { return s.view.shownId !== ""; });
        compare(idsOf(s.feed), ids.slice().sort().join());
        compare(s.view.shownId, ids[2]);
        verify(s.feed.error !== Errors.ErrorKind.NONE);
        // Date, place and heart come along.
        tryVerify(function() { return s.view.isCovering; });
        compare(s.feed.info(ids[2]), null);
        verify(ids.includes(next(s)));
    }

    function test_infoComesAlong() {
        setWidget();
        const first = start();
        tryVerify(function() { return first.view.shownId !== ""; });
        const id = first.view.shownId;
        first.feed.lookUp(id);
        tryVerify(function() { return first.feed.info(id) !== null; });
        wait(written);
        first.view.destroy();
        first.feed.destroy();

        change("fail=drop");
        const s = start();
        tryVerify(function() { return s.view.shownId === id; });
        compare(s.feed.info(id).place, "Hamburg");
        compare(s.feed.isFavorite(id), true);
    }

    function test_awayWhileRunning_data() {
        setWidget();
        return [{ tag: "drop" }, { tag: "503" }];
    }

    function test_awayWhileRunning(data) {
        setWidget();
        const s = start();
        tryVerify(function() { return s.view.shownId !== ""; });
        const ids = [s.view.shownId, next(s), next(s)];
        wait(written);
        change("fail=" + data.tag);

        // The first turn finds out, the following ones show kept photos.
        s.view.advance();
        tryVerify(function() { return s.feed.photos.length === 3; });
        verify(s.feed.photoError !== Errors.ErrorKind.NONE);
        for (let i = 0; i < 4; i++) {
            wait(50);
            verify(ids.includes(next(s)));
        }
        verify(s.feed.photoError !== Errors.ErrorKind.NONE);

        // Back: the list of before, and the photo on screen stays.
        const shown = s.view.shownId;
        change("");
        tryVerify(function() { return s.feed.photos.length === 30; });
        compare(s.feed.photoError, Errors.ErrorKind.NONE);
        wait(200);
        compare(s.view.shownId, shown);
    }

    // Started without the server: the list that comes does not cut the photo on screen.
    function test_comesBackAfterStart() {
        setWidget();
        const ids = seen(2, { kind: "random" });
        change("fail=drop");
        const s = start({ kind: "random" });
        tryVerify(function() { return s.view.shownId === ids[1]; });
        const shown = [];
        s.feed.photosChanged.connect(function() { shown.push(s.view.shownId); });

        change("");
        retryNow(s.feed);
        tryCompare(s.feed, "error", Errors.ErrorKind.NONE);
        wait(200);
        compare(s.view.shownId, ids[1]);
        verify(s.feed.photos.some(function(p) { return p.id === ids[1]; }));
    }

    function test_hiddenIsForgotten() {
        setWidget();
        const ids = seen(2);
        const s = start({ hidden: [ids[0]] });
        tryVerify(function() { return s.view.shownId !== ""; });
        wait(written);
        s.view.destroy();
        s.feed.destroy();

        change("fail=drop");
        const feed = newFeed();
        tryVerify(function() { return feed.photos.length > 0; });
        verify(!feed.photos.some(function(p) { return p.id === ids[0]; }));
    }

    function test_goneIsForgotten() {
        setWidget();
        const ids = seen(2);
        const s = start();
        tryVerify(function() { return s.view.shownId !== ""; });
        change("deleted=" + ids[1]);
        let answered = false;
        s.feed.checkPhoto(ids[1], function() { answered = true; });
        tryVerify(function() { return answered; });
        wait(written);
        s.view.destroy();
        s.feed.destroy();

        change("fail=drop");
        const feed = newFeed();
        tryVerify(function() { return feed.photos.length > 0; });
        verify(!feed.photos.some(function(p) { return p.id === ids[1]; }));
    }

    function test_refusedKeyShowsNone() {
        setWidget();
        seen(2);
        const feed = newFeed({ apiKey: "revoked" });
        tryCompare(feed, "error", Errors.ErrorKind.KEY);
        compare(feed.photos.length, 0);
    }

    // With the real state: the key from the wallet, and none of it while that is locked.
    function test_widgetState() {
        setWidget();
        let stored = false;
        createTemporaryObject(stores, test).save(server, "key", function(ok) { stored = ok; });
        tryVerify(function() { return stored; });
        seen(2);
        change("fail=drop");

        const state = createTemporaryObject(states, test,
            { settings: createTemporaryObject(configs, test), widgetId: widget });
        tryVerify(function() { return state.feed.photos.length === 2; });
        compare(state.error, Errors.ErrorKind.UNREACHABLE);

        DBus.SessionBus.isLocked = true;
        const locked = createTemporaryObject(states, test,
            { settings: createTemporaryObject(configs, test), widgetId: widget });
        tryCompare(locked, "error", Errors.ErrorKind.LOCKED);
        wait(200);
        compare(locked.feed.photos.length, 0);
    }

    function daily() {
        const feed = newFeed({ keepsPlace: false, shuffle: true });
        return { feed: feed, view: createTemporaryObject(dailies, test, { feed: feed }) };
    }

    function test_photoOfTheDay() {
        setWidget();
        const first = daily();
        tryVerify(function() { return first.view.shownId !== ""; });
        const id = first.view.shownId;
        wait(written);
        first.view.destroy();
        first.feed.destroy();

        change("fail=drop");
        const s = daily();
        tryVerify(function() { return s.view.shownId === id; });
    }

    // A new day begins while the server is away: a kept photo, not yesterday's error.
    function test_newDayOffline() {
        setWidget();
        const s = daily();
        tryVerify(function() { return s.view.shownId !== ""; });
        const id = s.view.shownId;
        wait(written);
        change("fail=drop");

        // A photo that does not come tells that the server is away.
        s.feed.loadPhoto("favorite-0029", function() {});
        tryVerify(function() { return s.feed.photos.length === 1; });
        DailyStore.forget(widget);
        s.view.update();
        compare(s.view.shownId, id);
        compare(DailyStore.load(widget, s.feed.chosenSource, DailyStore.dayOf(new Date(), 0)), "");
    }

    // The key is in no file of the database, neither as it is nor hashed.
    function test_keyIsNotStored() {
        setWidget();
        const key = "key-read-only";
        const ids = seen(2, { apiKey: key });
        const folder = String(StandardPaths.writableLocation(StandardPaths.AppDataLocation))
            .replace("file://", "") + "/QML/OfflineStorage";
        let found = null;
        API._json(server, "", "database?path=" + encodeURIComponent(folder) + "&secret=" + key
                  + "&control=" + ids[0], null, function(err, answer) { found = answer; });
        tryVerify(function() { return found !== null; });
        // The right file: it has the photo.
        compare(found.control, true);
        compare(found.secret, false);
    }

    // One photo whose transfer breaks off, the server being there: skipped, no stand-in.
    function test_oneBrokenPhoto() {
        setWidget();
        const s = start();
        tryVerify(function() { return s.view.shownId !== ""; });
        next(s);
        wait(written);
        change("fail=drop&only=favorite-0002");
        const before = requests().length;
        const shown = [];
        s.view.shownIdChanged.connect(function() { shown.push(s.view.shownId); });
        s.view.intervalSeconds = 1;

        tryVerify(function() { return shown.length >= 3; }, 8000);
        // Qt itself sends a dropped request again.
        const asked = requests().slice(before).filter(function(path) { return path.includes("favorite-0002"); });
        verify(asked.length <= 4, asked.length + " requests");
        compare(s.feed.photos.length, 30);
    }

    // Another source while kept photos stand in: the new one never comes with the old photos.
    function test_noOldListForNewSource() {
        setWidget();
        const s = daily();
        tryVerify(function() { return s.view.shownId !== ""; });
        wait(written);
        change("fail=drop");
        s.view.destroy();
        const slides = createTemporaryObject(slideshows, test, { feed: s.feed });
        tryVerify(function() { return slides.shownId !== ""; });
        slides.advance();
        tryVerify(function() { return s.feed.photoError !== Errors.ErrorKind.NONE; });
        tryVerify(function() { return s.feed.photos.length === 1; });
        slides.destroy();
        wait(0);

        const old = s.feed.chosenSource;
        const stale = [];
        s.feed.photosChanged.connect(function() {
            if (s.feed.listSource !== old && s.feed.photos.length > 0) {
                stale.push(s.feed.photos.length);
            }
        });
        const view = createTemporaryObject(dailies, test, { feed: s.feed });
        s.feed.kind = "recent";
        tryVerify(function() { return s.feed.listSource === s.feed.chosenSource; });
        wait(200);
        compare(stale.length, 0);
        compare(DailyStore.load(widget, s.feed.chosenSource, DailyStore.dayOf(new Date(), 0)), "");
    }

    function keptIds(source) {
        return Store.photos(server + " " + source).map(function(p) { return p.id; }).sort().join();
    }

    // Gone at the server, and shown by no list since: asked about, without a word in the log.
    function test_goneMeanwhile() {
        setWidget();
        seen(6);
        change("deleted=favorite-0000&trashed=favorite-0001&archived=favorite-0002"
               + "&locked=favorite-0003&removed=favorite-0004");
        failOnWarning(/Immich Photo Widget/);
        const feed = newFeed();
        tryVerify(function() { return keptIds("favorites") === "favorite-0004,favorite-0005"; });
        verify(feed.photos.length > 0);
    }

    // A list read to its end tells by itself what has left.
    function test_leftACompleteList() {
        setWidget();
        const album = { kind: "album", ids: ["shared"] };
        seen(2, album);
        compare(keptIds("album shared"), "daughters,own");
        change("removed=daughters");
        const before = requests().length;
        newFeed(album);
        tryVerify(function() { return keptIds("album shared") === "own"; });
        compare(requests().slice(before).filter(function(p) { return p.includes("assets/daughters"); }).length, 0);
    }

    // A new key may be another account: nothing of the old one stays, for any widget.
    function test_newKey() {
        setWidget();
        let stored = false;
        createTemporaryObject(stores, test).save(server, "key", function(ok) { stored = ok; });
        tryVerify(function() { return stored; });
        seen(2);
        const photo = { widget: widget + "b", source: server + " recent", server: server, id: "other",
                        uri: "data:x", info: null, favorite: null };
        Store.keep(photo, Date.now());
        Store.keep(Object.assign({}, photo, { widget: widget + "c", source: "https://nas recent",
                                              server: "https://nas" }), Date.now());

        const settings = createTemporaryObject(configs, test);
        const state = createTemporaryObject(states, test, { settings: settings, widgetId: widget });
        tryVerify(function() { return state.feed.photos.length > 0; });
        // Not at the start.
        compare(Store.photos(server + " favorites").length, 2);

        settings.keyRevision = 2;
        compare(keptIds("favorites"), "");
        compare(keptIds("recent"), "");
        compare(Store.photos("https://nas recent").length, 1);
    }

    // No address any more: its photos go, unless another widget still shows them.
    function test_addressCleared_data() {
        return [{ tag: "alone" }, { tag: "shared" }];
    }

    function test_addressCleared(data) {
        setWidget();
        seen(2);
        if (data.tag === "shared") {
            Store.claim(widget + "b", server + " favorites", Date.now());
        }
        const feed = newFeed();
        tryVerify(function() { return feed.photos.length > 0; });
        feed.serverUrl = "";
        tryCompare(feed, "error", Errors.ErrorKind.NOT_CONNECTED);
        compare(Store.photos(server + " favorites").length, data.tag === "shared" ? 2 : 0);
    }

    // The server takes the request and says nothing: kept photos, while the list is still awaited.
    function test_silentServer() {
        setWidget();
        const ids = seen(2);
        change("hold=search");
        const s = start();
        tryVerify(function() { return s.view.shownId === ids[1]; }, 8000);
        compare(s.feed.photos.length, 2);
        compare(s.feed.loading, true);

        change("");
        tryCompare(s.feed, "loading", false);
        compare(s.feed.photos.length, 30);
        compare(s.view.shownId, ids[1]);
    }

    function renewed(feed) {
        feed.refresh();
        tryCompare(feed, "loading", false);
    }

    // A list with nothing missing must not put off the question for a day.
    function test_archivedAfterTheStart() {
        setWidget();
        const s = start();
        tryVerify(function() { return s.view.shownId !== ""; });
        next(s);
        next(s);
        wait(written);
        renewed(s.feed);
        change("archived=favorite-0000");
        renewed(s.feed);
        renewed(s.feed);
        tryVerify(function() { return keptIds("favorites") === "favorite-0001,favorite-0002"; });
    }

    // A random list leaves photos out by chance, which says nothing about them.
    function test_randomListsAskOnce() {
        setWidget();
        const s = start({ kind: "random" });
        tryVerify(function() { return s.view.shownId !== ""; });
        const left = s.view.shownId;
        next(s);
        wait(written);
        const before = requests().length;
        // Not to have to reach the end each time.
        s.feed.keepsPlace = false;
        for (let i = 0; i < 6; i++) {
            change(i % 2 === 0 ? "removed=" + left : "");
            renewed(s.feed);
            wait(100);
        }

        const asked = requests().slice(before);
        compare(asked.filter(function(path) { return path.endsWith("/assets/" + left); }).length, 1);
    }

    // A record the server answers with an error every time does not keep the others from theirs.
    function test_oneRecordFails() {
        setWidget();
        seen(6);
        change("removed=favorite-0000,favorite-0001,favorite-0002,favorite-0003,favorite-0004"
               + "&deleted=favorite-0002&fail=500&only=favorite-0004");
        newFeed();
        tryVerify(function() { return !keptIds("favorites").includes("favorite-0002"); });
    }

    // The list takes its time: a kept photo shows, but it is not today's choice.
    function test_slowListOfTheDay() {
        setWidget();
        seen(3);
        change("hold=search");
        const s = daily();
        tryVerify(function() { return s.view.shownId !== ""; }, 8000);
        const passing = s.view.shownId;
        const today = DailyStore.dayOf(new Date(), 0);
        compare(DailyStore.load(widget, s.feed.chosenSource, today), "");
        for (let i = 0; i < 5; i++) {
            s.view.update();
            wait(100);
            compare(s.view.shownId, passing);
        }

        wait(1000);
        change("");
        tryCompare(s.feed, "loading", false);
        tryVerify(function() { return DailyStore.load(widget, s.feed.chosenSource, today) !== ""; });
        const chosen = DailyStore.load(widget, s.feed.chosenSource, today);
        verify(s.feed.photos.some(function(p) { return p.id === chosen; }));
        tryCompare(s.view, "shownId", chosen);
    }

    // Another widget took a new key: this one, with the old key, stores nothing until it has
    // read its own anew.
    function test_keyOutdated() {
        setWidget();
        let stored = false;
        createTemporaryObject(stores, test).save(server, "key", function(ok) { stored = ok; });
        tryVerify(function() { return stored; });
        const state = createTemporaryObject(states, test,
            { settings: createTemporaryObject(configs, test), widgetId: widget });
        const s = { view: createTemporaryObject(slideshows, test, { feed: state.feed }) };
        tryVerify(function() { return s.view.shownId !== ""; });
        wait(written);
        compare(keptIds("favorites"), "favorite-0000");

        // As the other widget does it.
        Store.forgetServer(server);
        const reads = DBus.SessionBus.reads;
        next(s);
        wait(written);
        // The same key: the photo on screen is kept at once.
        compare(keptIds("favorites"), "favorite-0001");
        compare(DBus.SessionBus.reads, reads + 1);

        next(s);
        wait(written);
        compare(keptIds("favorites"), "favorite-0001,favorite-0002");
    }

    // Two widgets; one takes a new key, the other one goes on and has its photos when it counts.
    function test_otherWidgetsNewKey() {
        setWidget();
        let stored = false;
        createTemporaryObject(stores, test).save(server, "key", function(ok) { stored = ok; });
        tryVerify(function() { return stored; });
        const state = createTemporaryObject(states, test,
            { settings: createTemporaryObject(configs, test), widgetId: widget });
        const s = { view: createTemporaryObject(slideshows, test, { feed: state.feed }) };
        tryVerify(function() { return s.view.shownId !== ""; });
        next(s);
        next(s);
        wait(written);

        const settings = createTemporaryObject(configs, test, { keyRevision: 0 });
        createTemporaryObject(states, test, { settings: settings, widgetId: widget + "b" });
        settings.keyRevision = 1;
        compare(keptIds("favorites"), "");

        for (let i = 0; i < 11; i++) {
            next(s);
        }
        renewed(state.feed);
        wait(written);
        change("fail=drop");
        s.view.destroy();
        state.feed.reload();
        tryVerify(function() { return state.feed.photos.length > 0; });
    }

    // A locked wallet at the new read: said once, no asking over and over.
    function test_outdatedAndLocked() {
        setWidget();
        let stored = false;
        createTemporaryObject(stores, test).save(server, "key", function(ok) { stored = ok; });
        tryVerify(function() { return stored; });
        const state = createTemporaryObject(states, test,
            { settings: createTemporaryObject(configs, test), widgetId: widget });
        const s = { view: createTemporaryObject(slideshows, test, { feed: state.feed, intervalSeconds: 1 }) };
        tryVerify(function() { return s.view.shownId !== ""; });
        wait(written);
        let asked = 0;
        state.feed.keyOutdated.connect(function() { asked++; });

        DBus.SessionBus.isLocked = true;
        Store.forgetServer(server);
        s.view.advance();
        tryCompare(state, "error", Errors.ErrorKind.LOCKED);
        wait(2500);
        compare(asked, 1);
        compare(keptIds("favorites"), "");
    }
}
