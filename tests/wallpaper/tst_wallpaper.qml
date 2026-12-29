import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../build/wallpaper/contents/ui"
import "../../build/wallpaper/contents/ui/ImmichApi.js" as API
import "../../build/wallpaper/contents/ui/ChoiceStore.js" as Choices
import "../../build/wallpaper/contents/ui/Database.js" as Database
import "../../build/wallpaper/contents/ui/ErrorKinds.js" as Errors

// The wallpaper as packed: tests/run.sh lays the package out in build/wallpaper first.
TestCase {
    id: test
    name: "Wallpaper"
    when: windowShown
    width: 800
    height: 600
    visible: true

    readonly property string server: "http://127.0.0.1:18283/v4"
    // The desktop's, as Plasma puts the wallpaper into its item.
    readonly property QtObject plasmoid: QtObject {
        signal contextualActionsAboutToShow()
    }

    Component {
        id: configs
        QtObject {
            property string serverUrl: ""
            property int keyRevision: 0
            property bool setupOpen: false
            property string viewMode: "slideshow"
            property int slideshowInterval: 3600
            property int refreshInterval: 300
            property int photoCount: 5
            property string contentSource: "recent"
            property string albumId: ""
            property var albumName: []
            property string personId: ""
            property var personName: []
            property string themes: ""
            property string themeWord: ""
            property string period: "all"
            property bool inSeason: false
            property bool useAllPhotos: false
            property var hiddenPhotos: []
            property bool showDateAndPlace: false
            property bool pauseOnBattery: false

            property int written: 0
            signal valueChanged(string key)
            onHiddenPhotosChanged: valueChanged("hiddenPhotos")

            function writeConfig() {
                written++;
            }
        }
    }
    Component { id: stores; KeyStore {} }
    Component { id: texts; ErrorTexts {} }

    function init() {
        DBus.SessionBus.reset();
        DBus.UPower.set({ isThere: true, hasBattery: false });
        Qt.application.name = "plasmashell";
        change("");
    }

    function cleanupTestCase() {
        change("");
    }

    function change(query) {
        const got = { done: false };
        API._json(server, "", "change?" + query, null, function() { got.done = true; });
        tryVerify(function() { return got.done; });
    }

    function store(address = server, key = "key") {
        const got = { ok: null };
        createTemporaryObject(stores, test).save(address, key, function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
        DBus.SessionBus.reads = 0;
    }

    function load(file, properties) {
        const url = Qt.resolvedUrl("../../build/wallpaper/contents/ui/" + file);
        const component = Qt.createComponent(url);
        compare(component.status, Component.Ready, component.errorString());
        return createTemporaryObject(component, test, properties);
    }

    function wallpaper(changes) {
        // Stays: the wallpaper, destroyed after the test, still reads it.
        const settings = configs.createObject(test, changes || {});
        const view = load("main.qml", { configuration: settings, width: width, height: height });
        return { view: view, settings: settings };
    }

    function connected(changes) {
        store();
        return wallpaper(Object.assign({ serverUrl: server, keyRevision: 1 }, changes || {}));
    }

    function notice(w) {
        const label = findChild(w.view, "notice");
        return label.visible ? label.text : "";
    }

    function action(w, text) {
        return Array.from(w.view.contextualActions).find(function(a) { return a.text === text; });
    }

    function shows(w) {
        return w.view._hasPhoto;
    }

    function test_shows() {
        const w = connected();
        verify(w.view.loading);
        tryVerify(function() { return shows(w); });
        verify(!w.view.loading);
        compare(notice(w), "");
        verify(action(w, "Next photo").visible);
        verify(!action(w, "Hidden photos…").visible);
        verify(!action(w, "Check again").visible);
    }

    // The photo turned under the open menu.
    function test_menuMeansItsPhoto() {
        const w = connected();
        tryVerify(function() { return shows(w); });
        const actions = w.view._actions, first = actions.photoId;
        plasmoid.contextualActionsAboutToShow();
        verify(w.view._photos.aim.isHolding);
        actions.next();
        tryVerify(function() { return actions.photoId !== first; });
        action(w, "Don't show this photo again").trigger();
        compare(w.settings.hiddenPhotos, [first]);
        verify(!w.view._photos.aim.isHolding);
    }

    // A calm sentence, and nothing asked of the wallet.
    function test_notConnected() {
        const w = wallpaper();
        tryVerify(function() { return notice(w).startsWith("Connect to your photo server"); });
        compare(DBus.SessionBus.reads, 0);
        verify(!w.view.loading);
    }

    function test_lockScreen() {
        store();
        DBus.SessionBus.reset();
        Qt.application.name = "kscreenlocker_greet";
        const w = wallpaper({ serverUrl: server, keyRevision: 1 });
        wait(500);
        compare(notice(w), "Photos are not shown on the lock screen.");
        compare(w.view._photos, null);
        compare(DBus.SessionBus.reads, 0);
        verify(!w.view.loading);
        verify(!action(w, "Next photo").visible);
    }

    function test_hide() {
        const w = connected();
        tryVerify(function() { return shows(w) && action(w, "Don't show this photo again").visible; });
        action(w, "Don't show this photo again").trigger();
        compare(w.settings.hiddenPhotos.length, 1);
        compare(w.settings.written, 1);
        const id = w.settings.hiddenPhotos[0];
        verify(action(w, "Hidden photos…").visible);

        action(w, "Hidden photos…").trigger();
        const window = findChild(w.view, "hiddenWindow");
        verify(window.visible);
        const tile = function() { return findChild(findChild(window, "content").item, "hidden-" + id); };
        tryVerify(function() { return tile() !== null; });
        tile().clicked();
        compare(w.settings.hiddenPhotos.length, 0);
        window.close();
        compare(w.settings.written, 2);
    }

    function test_refusedKey() {
        const w = connected();
        change("fail=401");
        const again = action(w, "Check again");
        tryVerify(function() { return again.visible; });
        compare(notice(w), "Please connect again in the settings.");

        change("");
        again.trigger();
        tryVerify(function() { return shows(w); });
    }

    // The widget saved another key: the wallpaper takes it from the wallet before saying anything.
    function test_renewedKey() {
        const w = connected({ refreshInterval: 1 });
        tryVerify(function() { return shows(w); });
        const id = Object.keys(DBus.SessionBus.entries)[0];
        DBus.SessionBus.entries[id] = "key-read-only";
        change("fail=401&once=1");

        tryVerify(function() { return String(w.view._photos.actions.feed.apiKey) === "key-read-only"; }, 4000);
        compare(notice(w), "");
    }

    // Renewed only after the wallpaper had said it is refused (QA round 2, Q2-04).
    function test_renewedLater_data() {
        return [{ tag: "by itself", lookTime: 300, isAsked: false },
                { tag: "next photo", lookTime: 600000, isAsked: true }];
    }

    function test_renewedLater(data) {
        const w = connected({ refreshInterval: 1 });
        tryVerify(function() { return shows(w); });
        w.view._photos.lookTime = data.lookTime;
        change("fail=401");
        tryVerify(function() { return notice(w) === "Please connect again in the settings."; }, 4000);
        w.settings.refreshInterval = 3600;

        change("");
        DBus.SessionBus.entries[Object.keys(DBus.SessionBus.entries)[0]] = "key-read-only";
        if (data.isAsked) {
            action(w, "Next photo").trigger();
        }
        tryVerify(function() { return notice(w) === ""; }, 4000);
        compare(String(w.view._photos.actions.feed.apiKey), "key-read-only");
    }

    // The same refused key: asked once more, then no more, also after the next try at 7 s.
    function test_wrongKeyAsksOnce() {
        store(server, "old");
        const w = wallpaper({ serverUrl: server, keyRevision: 1 });
        tryVerify(function() { return notice(w) === "Please connect again in the settings."; });
        wait(9000);
        compare(DBus.SessionBus.reads, 2);

        // Asked for by hand: the key is loaded anew, and read once more when refused.
        action(w, "Check again").trigger();
        tryCompare(DBus.SessionBus, "reads", 4);
    }

    // Plasma 6.2 and 6.3 do not tell the wallpaper that the screen is locked: it asks.
    function test_lockedSessionNoReread() {
        store(server, "old");
        DBus.SessionBus.lockScreen(true);
        const w = wallpaper({ serverUrl: server, keyRevision: 1 });
        tryVerify(function() { return notice(w) === "Please connect again in the settings."; });
        wait(500);
        compare(DBus.SessionBus.reads, 1);
    }

    function test_refusedOverPhoto_data() {
        return [{ tag: "401", sentence: "Please connect again in the settings." },
                { tag: "403", sentence: "The settings list what the API key must be allowed to do." }];
    }

    // Only the settings help: it must be said although a photo shows.
    function test_refusedOverPhoto(data) {
        const w = connected({ refreshInterval: 1 });
        tryVerify(function() { return shows(w); });
        change("fail=" + data.tag);

        tryVerify(function() { return notice(w) === data.sentence; }, 4000);
        verify(shows(w));
        verify(action(w, "Check again").visible);
    }

    // What passes by itself stays quiet over a photo.
    function test_outageOverPhoto() {
        const w = connected({ refreshInterval: 1 });
        tryVerify(function() { return shows(w); });
        change("fail=500");
        wait(2500);
        compare(notice(w), "");
        verify(!action(w, "Check again").visible);
    }

    function test_noWordsOfTheWidget() {
        const w = connected();
        tryVerify(function() { return shows(w); });
        const errorTexts = createTemporaryObject(texts, test);
        // What the lists of albums and people in the settings can run into
        const listed = ["UNREACHABLE", "KEY", "PERMISSION", "SERVER", "GONE", "NOT_CONNECTED", "LOCKED"];
        // Only the ping of the setup finds these, which says them with the address.
        const ofPing = ["PLAIN_ONLY", "MOVED"];
        for (const name in Errors.ErrorKind) {
            if (ofPing.includes(name)) {
                continue;
            }
            const kind = Errors.ErrorKind[name];
            const said = [w.view._photos.sentenceFor(kind),
                          listed.includes(name) ? errorTexts.listText(kind) : ""].join(" ");
            verify(!/widget|“More”/i.test(said), name + ": " + said);
        }
    }

    function test_serverBroken() {
        change("fail=500");
        // A server of its own: kept photos of the other tests would stand in for the sentence.
        const address = server.replace("v4", "v3");
        store(address);
        const w = wallpaper({ serverUrl: address, keyRevision: 1 });
        tryVerify(function() { return notice(w) === "The photos come back by themselves."; });
    }

    function test_dateAndPlace() {
        const w = connected();
        tryVerify(function() { return shows(w); });
        const label = findChild(w.view, "caption");
        wait(300);
        compare(label.text, "");

        w.settings.showDateAndPlace = true;
        tryVerify(function() { return label.text !== ""; });
    }

    // ---- The settings page ----

    function page(changes) {
        return load("config.qml", Object.assign({ width: 600 }, changes || {}));
    }

    function item(view, name) {
        return findChild(view, name);
    }

    // A key the widget stored: the address is enough.
    // Plasma 6.3 makes the page as high as it asks to be and scrolls nothing: it must ask for
    // little and scroll by itself.
    function test_scrollsItself() {
        store();
        const p = page({ height: 300, cfg_serverUrl: server, cfg_keyRevision: 1,
                         cfg_viewMode: "slideshow", cfg_contentSource: "recent", cfg_period: "all" });
        tryVerify(function() { return item(p, "showDateAndPlace") !== null && p.contentHeight > 500; });
        verify(p.implicitHeight < 500, p.implicitHeight);

        const last = item(p, "showDateAndPlace");
        last.forceActiveFocus(Qt.TabFocusReason);
        tryVerify(function() {
            const top = last.mapToItem(p, 0, 0).y;
            return top >= 0 && top + last.height <= p.height;
        });
    }

    // What a widget noted is taken over with one click.
    function test_sameAsWidget() {
        store();
        const w = page({ cfg_viewMode: "slideshow", cfg_contentSource: "recent" });
        tryVerify(function() { return item(w, "address") !== null; });
        verify(!item(w, "share").visible);

        Choices.save("widget", { serverUrl: server, contentSource: "favorites", period: "year", inSeason: false }, Date.now());
        const p = page({ cfg_viewMode: "slideshow", cfg_contentSource: "recent" });
        tryVerify(function() { return item(p, "share") !== null && item(p, "share").visible; });
        item(p, "share").clicked();
        tryVerify(function() { return item(p, "pressOk").visible; });
        compare(p.cfg_serverUrl, server);
        compare(p.cfg_contentSource, "favorites");
        compare(p.cfg_period, "year");
        Database.run(function(tx) { tx.executeSql("DELETE FROM widget_choice"); });
    }

    function atChoice() {
        store();
        const p = page({ cfg_viewMode: "slideshow", cfg_contentSource: "recent" });
        tryVerify(function() { return item(p, "address") !== null; });
        item(p, "address").text = server;
        item(p, "next").clicked();
        tryVerify(function() { return item(p, "key") !== null && item(p, "next").enabled; });
        item(p, "next").clicked();
        tryVerify(function() { return item(p, "favorites") !== null && item(p, "next").enabled; });
        return p;
    }

    // Plasma's "OK" does not wait for "Done": what shows as chosen is what is stored.
    function test_choiceCountsAtOnce() {
        const p = atChoice();
        item(p, "favorites").clicked();
        verify(p.cfg_contentSource.includes("favorites"), p.cfg_contentSource);
    }

    function said(of, found = []) {
        if (typeof of.text === "string" && of.visible) {
            found.push(of.text);
        }
        Array.from(of.children).forEach(function(child) { said(child, found); });
        return found.join(" ");
    }

    // A mix is shared out without naming a setting which only the widget has.
    function test_mixNamesNoNumber() {
        const p = atChoice();
        item(p, "recent").clicked();
        item(p, "favorites").clicked();
        tryVerify(function() { return said(item(p, "setupLoader")).includes("equally often"); });
        verify(!said(item(p, "setupLoader")).includes("Number of photos"));

        item(p, "next").clicked();
        tryVerify(function() { return said(item(p, "choices")).includes("equally often"); });
        verify(!said(item(p, "choices")).includes("Number of photos"));
    }

    function connectedPage() {
        store();
        const p = page({ cfg_serverUrl: server, cfg_keyRevision: 1, cfg_viewMode: "slideshow",
                         cfg_contentSource: "recent", cfg_period: "all" });
        tryVerify(function() { return item(p, "card").sign === "✓"; });
        return p;
    }

    function changeTo(p, address, key) {
        p._change();
        tryVerify(function() { return item(p, "address") !== null; });
        item(p, "address").text = address;
        item(p, "next").clicked();
        tryVerify(function() { return item(p, "key") !== null; });
        item(p, "key").text = key;
    }

    // At the size of Plasma's window: the way back must not be below the edge.
    function test_cancelInView() {
        const p = connectedPage();
        p.height = p.implicitHeight;
        p._change();
        tryVerify(function() { return item(p, "address") !== null; });
        // Once the layout rests
        wait(200);
        const cancel = item(p, "cancelChange");
        verify(cancel.visible);
        const bottom = cancel.mapToItem(p, 0, cancel.height).y;
        verify(bottom <= p.height, bottom + " of " + p.height);
    }

    // Once connected anew there is nothing to take back: no button promises it.
    function test_noCancelOnceConnected() {
        const p = connectedPage();
        changeTo(p, server.replace("v4", "v3"), "key");
        verify(item(p, "cancelChange").visible);
        item(p, "next").clicked();
        tryVerify(function() { return item(p, "favorites") !== null; });
        verify(!item(p, "cancelChange").visible);
    }

    // The wallet may still be writing: the old key of this address must survive.
    function test_cancelKeepsTheOldKey() {
        const p = connectedPage();
        const id = Object.keys(DBus.SessionBus.entries)[0];
        changeTo(p, server, "key-read-only");
        DBus.SessionBus.holdAt = "writePassword";
        item(p, "next").clicked();
        tryVerify(function() { return DBus.SessionBus.held.length === 1; });

        item(p, "cancelChange").clicked();
        DBus.SessionBus.release();
        wait(200);
        compare(DBus.SessionBus.entries[id], "key");
        compare(p.cfg_keyRevision, 1);
        verify(item(p, "choices").visible);
        // Nothing was connected, so nothing is announced.
        tryVerify(function() { return item(p, "card").sign === "✓"; });
        verify(!item(p, "pressOk").visible);
    }

    // "Change" means the address: it is not held up by asking about the old key.
    function test_changeIsNotHeldUp() {
        const p = connectedPage();
        change("fail=401");
        p._change();
        tryVerify(function() { return item(p, "address") !== null; });
        const setup = item(p, "setupLoader").item;
        verify(!setup._isBusy);
        // The stored photos were chosen, not preselected.
        verify(setup.isAgain);
        wait(500);
        compare(setup._problem, "");
    }

    function test_switches() {
        DBus.UPower.set({ isThere: true, hasBattery: true });
        const p = connectedPage();
        // All in view, so that the clicks reach.
        p.height = 2000;
        tryVerify(function() {
            return item(p, "pauseOnBattery") !== null && item(p, "pauseOnBattery").visible;
        });
        mouseClick(item(p, "pauseOnBattery"));
        compare(p.cfg_pauseOnBattery, true);

        compare(item(p, "useAllPhotos").checked, false);
        mouseClick(item(p, "useAllPhotos"));
        compare(p.cfg_useAllPhotos, true);
    }

    function test_setupWithStoredKey() {
        store();
        const p = page({ cfg_viewMode: "slideshow", cfg_contentSource: "recent" });
        verify(!item(p, "choices").visible);
        tryVerify(function() { return item(p, "address") !== null; });
        item(p, "address").text = server;
        item(p, "next").clicked();
        tryVerify(function() { return item(p, "key") !== null && item(p, "next").enabled; });
        item(p, "next").clicked();
        tryVerify(function() { return item(p, "recent") !== null && item(p, "next").enabled; });
        compare(p.cfg_serverUrl, server);
        compare(p.cfg_keyRevision, 1);

        item(p, "next").clicked();
        verify(item(p, "choices").visible);
        tryVerify(function() { return item(p, "pressOk").visible; });
    }

    function test_connectedPage() {
        store();
        const p = page({ cfg_serverUrl: server, cfg_keyRevision: 1, cfg_viewMode: "slideshow",
                         cfg_contentSource: "recent", cfg_period: "all" });
        tryVerify(function() { return item(p, "card").sign === "✓"; });
        verify(item(p, "choices").visible);
        verify(!item(p, "pressOk").visible);
        compare(item(p, "setupLoader").item, null);

        p._change();
        tryVerify(function() { return item(p, "address") !== null; });
        compare(item(p, "address").text, server);
        item(p, "cancelChange").clicked();
        verify(item(p, "choices").visible);
        compare(p.cfg_serverUrl, server);
    }

    // ---- Two portraits side by side ----

    // The album "posed" has two portraits, "tall-a" and "turned-c", and a landscape one.
    function pair(changes) {
        const w = connected(Object.assign({ contentSource: "album", albumId: "posed" }, changes || {}));
        w.view.height = 360;
        tryVerify(function() { return shows(w) && w.view._actions.isPair; });
        return w;
    }

    function test_hideOneOfTwo_data() {
        return [
            { tag: "left", side: "left", hidden: "tall-a", stays: "turned-c" },
            { tag: "right", side: "right", hidden: "turned-c", stays: "tall-a" }
        ];
    }

    // With two, "this photo" would not say which one is meant.
    function test_hideOneOfTwo(data) {
        const w = pair();
        verify(!action(w, "Don't show this photo again").visible);
        const hide = action(w, "Don't show the " + data.side + " photo again");
        verify(hide && hide.visible);
        hide.trigger();
        compare(JSON.stringify(w.settings.hiddenPhotos), JSON.stringify([data.hidden]));
        tryVerify(function() { return w.view._actions.photoId === data.stays && !w.view._actions.isPair; });
        verify(!hide.visible);
        verify(action(w, "Don't show this photo again").visible);
    }

    // Each of the two has its own date and place, below it.
    function test_captionsOfTwo() {
        const w = pair({ showDateAndPlace: true });
        const first = findChild(w.view, "caption");
        const second = findChild(w.view, "secondCaption");
        verify(second !== null);
        tryVerify(function() { return first.text !== "" && second.visible && second.text !== ""; });
        verify(first.width < w.view.width / 2);
        verify(second.mapToItem(w.view, 0, 0).x > w.view.width / 2);

        w.settings.showDateAndPlace = false;
        compare(first.text, "");
        compare(second.text, "");
    }

    // ---- Another server ----

    function chosenOnPage() {
        const p = connectedPage();
        p.cfg_contentSource = "album people";
        p.cfg_albumId = "shared";
        p.cfg_albumName = ["shared"];
        p.cfg_personId = "p-Lina";
        p.cfg_personName = ["Lina"];
        return p;
    }

    function picks(p) {
        return [p.cfg_albumId, p.cfg_albumName.length, p.cfg_personId, p.cfg_personName.length].join("|");
    }

    function test_otherServerDropsPicks_data() {
        return [
            { tag: "new key", key: "key", isStored: false },
            { tag: "key in the wallet", key: "", isStored: true }
        ];
    }

    // Albums and people belong to their server.
    function test_otherServerDropsPicks(data) {
        const other = server.replace("v4", "v3");
        const p = chosenOnPage();
        if (data.isStored) {
            store(other);
        }
        changeTo(p, other, data.key);
        item(p, "next").clicked();
        tryVerify(function() { return item(p, "favorites") !== null; });
        compare(picks(p), "|0||0");
        compare(p.cfg_contentSource, "album people");
    }

    // Typed another way, it is the same server.
    function test_sameServerKeepsPicks() {
        const p = chosenOnPage();
        changeTo(p, server.replace("http://", "") + "/", "key");
        item(p, "next").clicked();
        tryVerify(function() { return item(p, "favorites") !== null; });
        compare(picks(p), "shared|1|p-Lina|1");
    }

    // ---- "Cancel" takes back the choice of photos, too ----

    // An album is always read whole, and several people or themes give so many each.
    function test_howManyWithoutAll() {
        const p = connectedPage();
        const row = item(p, "allPhotos");
        verify(row.hint.includes("30"));
        for (const source of ["album", "people", "themes", "memories", "recent favorites"]) {
            p.cfg_contentSource = source;
            compare(row.hint, "", source);
        }
    }

    // Also what came from the widget and is not among the picks.
    function test_cancelKeepsThePeriod() {
        const p = connectedPage();
        p._change();
        p.cfg_period = "year";
        p.cfg_inSeason = true;
        item(p, "cancelChange").clicked();
        compare(p.cfg_period, "all");
        compare(p.cfg_inSeason, false);
    }

    function test_cancelKeepsTheChoice() {
        const p = connectedPage();
        p._change();
        tryVerify(function() { return item(p, "address") !== null; });
        item(p, "next").clicked();
        tryVerify(function() { return item(p, "key") !== null && item(p, "next").enabled; });
        item(p, "next").clicked();
        tryVerify(function() { return item(p, "favorites") !== null; });
        item(p, "favorites").clicked();

        item(p, "cancelChange").clicked();
        compare(p.cfg_contentSource, "recent");
    }

    // ---- A new photo of a shared album, in between ----

    // "shared-0045" came to the server just now.
    function between(changes) {
        change("extra=shared:62&uploaded=shared-0045:" + new Date().toISOString().slice(0, 10));
        const w = connected(Object.assign({ contentSource: "album", albumId: "shared",
                                            useAllPhotos: true }, changes || {}));
        tryVerify(function() { return shows(w); });
        const actions = w.view._photos.actions;
        for (let n = 0; actions.anchorId === ""; n++) {
            verify(n < 30);
            const before = actions.photoId;
            actions.next();
            tryVerify(function() { return actions.photoId !== before; });
        }
        compare(actions.photoId, "shared-0045");
        return w;
    }

    // It can be hidden like any other, and comes back with the rest.
    function test_hideBetween() {
        const w = between();
        verify(!w.view._actions.isPair);
        action(w, "Don't show this photo again").trigger();
        compare(JSON.stringify(w.settings.hiddenPhotos), JSON.stringify(["shared-0045"]));
        tryVerify(function() {
            return w.view._actions.photoId !== "" && w.view._actions.photoId !== "shared-0045";
        });

        w.view._actions.showHidden();
        compare(w.settings.hiddenPhotos.length, 0);
        verify(action(w, "Don't show this photo again").visible);
    }

    // Its sticker goes with date and place.
    function test_newSticker() {
        const w = between({ showDateAndPlace: true });
        const sticker = findChild(w.view, "newSticker");
        tryVerify(function() { return sticker.visible; });

        w.settings.showDateAndPlace = false;
        verify(!sticker.visible);
    }

    // "Done" with the stored key stores nothing new: the wallpaper must still read the wallet again.
    function test_doneReadsTheKeyAgain() {
        const p = connectedPage();
        p._change();
        tryVerify(function() { return item(p, "address") !== null; });
        item(p, "next").clicked();
        tryVerify(function() { return item(p, "key") !== null && item(p, "next").enabled; });
        item(p, "next").clicked();
        tryVerify(function() { return item(p, "favorites") !== null && item(p, "next").enabled; });
        item(p, "next").clicked();
        compare(p.cfg_setupOpen, false);
        compare(p.cfg_keyRevision, 2);
    }
}
