import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../build/wallpaper/contents/ui"
import "../../build/wallpaper/contents/ui/ImmichApi.js" as API

// The wallpaper as packed: tests/run.sh lays the package out in build/wallpaper first.
TestCase {
    id: test
    name: "Wallpaper"
    when: windowShown
    width: 800
    height: 600
    visible: true

    readonly property string server: "http://127.0.0.1:18283/v4"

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
            property bool shufflePhotos: false
            property bool useAllPhotos: false
            property var hiddenPhotos: []
            property bool showDateAndPlace: false
            property int dailyResetHour: 0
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

    function i18nd(domain, text) {
        const args = Array.from(arguments).slice(2);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18ndp(domain, one, many, count) {
        return (count === 1 ? one : many).replace("%1", count);
    }

    function init() {
        DBus.SessionBus.reset();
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

    function store(address = server) {
        const got = { ok: null };
        createTemporaryObject(stores, test).save(address, "key", function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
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
        verify(!action(w, "Show hidden photos again").visible);
        verify(!action(w, "Check again").visible);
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
        verify(action(w, "Show hidden photos again").visible);

        action(w, "Show hidden photos again").trigger();
        compare(w.settings.hiddenPhotos.length, 0);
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

    function test_serverBroken() {
        change("fail=500");
        const w = connected();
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
}
