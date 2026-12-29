import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../build/wallpaper/contents/ui"
import "../../build/wallpaper/contents/ui/ImmichApi.js" as API

// The widget made a new key while the wallpaper runs: the old one is refused from then on, by the
// list or first by a photo, and the wallet is read once.
TestCase {
    id: test
    name: "Renewed"
    when: windowShown
    width: 800
    height: 600
    visible: true

    readonly property string server: "http://127.0.0.1:18283/v4"
    readonly property string refused: "Please connect again in the settings."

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
            property bool useAllPhotos: true
            property var hiddenPhotos: []
            property bool showDateAndPlace: false
            property int dailyResetHour: 0
            property bool pauseOnBattery: false

            signal valueChanged(string key)

            function writeConfig() {}
        }
    }
    Component { id: stores; KeyStore {} }

    function init() {
        DBus.SessionBus.reset();
        DBus.UPower.set({ isThere: true, hasBattery: false });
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

    // A wallpaper which shows a photo, connected with "key"; its changes go along.
    function connected(changes, query = "") {
        change(query);
        const got = { ok: null };
        createTemporaryObject(stores, test).save(server, "key", function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
        DBus.SessionBus.reads = 0;

        const settings = configs.createObject(test, Object.assign({ serverUrl: server, keyRevision: 1 }, changes));
        const url = Qt.resolvedUrl("../../build/wallpaper/contents/ui/main.qml");
        const view = createTemporaryObject(Qt.createComponent(url), test,
                                           { configuration: settings, width: width, height: height });
        tryVerify(function() { return view._hasPhoto; });

        const w = { view: view, settings: settings, said: [], photos: view._photos.actions };
        const label = findChild(view, "notice");
        const hear = function() {
            if (label.visible && label.text !== "") {
                w.said.push(label.text);
            }
        };
        label.textChanged.connect(hear);
        label.visibleChanged.connect(hear);
        return w;
    }

    // The old key goes, the wallet holds `renewed` from now on.
    function renew(renewed, query) {
        DBus.SessionBus.entries[Object.keys(DBus.SessionBus.entries)[0]] = renewed;
        change("revoked=key" + query);
    }

    function test_photoFailsFirst_data() {
        return [
            { tag: "random", settings: { contentSource: "random" }, query: "" },
            { tag: "mix", settings: { contentSource: "recent favorites" }, query: "" },
            { tag: "newest, second part", settings: {}, query: "many=300", isSecondPart: true }
        ];
    }

    // The list is not asked for again in the middle of these: the next photo tells.
    function test_photoFailsFirst(data) {
        const w = connected(data.settings, data.query);
        const feed = w.photos.feed;
        if (data.isSecondPart) {
            const first = feed.photos.length;
            w.photos.show(feed.photos[first - 1].id);
            tryVerify(function() { return feed.photos.length > first && !w.photos.view.partnerId; }, 8000);
            wait(500);
        }

        renew("key-read-only", data.query ? "&" + data.query : "");
        w.photos.next();
        tryVerify(function() { return String(feed.apiKey) === "key-read-only"; }, 4000);
        tryVerify(function() { return feed.error === "" && feed.photoError === "" && !feed.loading; }, 4000);
        // The list starts anew, as after every change of the key.
        tryVerify(function() { return w.view._hasPhoto; });
        compare(w.said.join(), "");
        compare(DBus.SessionBus.reads, 2);
    }

    // The same old key in the wallet: said, and not read again.
    function test_sameKey() {
        const w = connected({ contentSource: "random" });
        renew("key", "");
        w.photos.next();
        tryVerify(function() { return w.said.includes(refused); }, 4000);
        wait(9000);
        compare(DBus.SessionBus.reads, 2);
    }

    // The wallet is left alone while the screen is locked, and read once it is not.
    function test_lockedUntilLater() {
        const w = connected({ contentSource: "random" });
        DBus.SessionBus.lockScreen(true);
        renew("key-read-only", "");
        w.photos.next();
        tryVerify(function() { return w.said.includes(refused); }, 4000);
        compare(DBus.SessionBus.reads, 1);

        DBus.SessionBus.lockScreen(false);
        tryVerify(function() { return String(w.photos.feed.apiKey) === "key-read-only"; }, 10000);
        compare(DBus.SessionBus.reads, 2);
    }

    // ---- Renewed only after the sentence ----

    function put(key) {
        DBus.SessionBus.entries[Object.keys(DBus.SessionBus.entries)[0]] = key;
    }

    // The old key is refused and still in the wallet; the wallet is looked into every second.
    function refusedFirst(settings, query = "") {
        const w = connected(Object.assign({ refreshInterval: 1 }, settings), query);
        w.view._photos.lookTime = 1000;
        renew("key", query ? "&" + query : "");
        w.photos.next();
        tryVerify(function() { return w.said.includes(refused); }, 4000);
        return w;
    }

    function asked() {
        const got = { list: null };
        API._json(server, "", "requests", null, function(err, list) { got.list = list; });
        tryVerify(function() { return got.list !== null; });
        return got.list.length;
    }

    function test_renewedAfterwards_data() {
        return test_photoFailsFirst_data();
    }

    function test_renewedAfterwards(data) {
        const w = refusedFirst(data.settings, data.query);
        put("key-read-only");
        tryVerify(function() { return String(w.photos.feed.apiKey) === "key-read-only"; }, 4000);
        tryVerify(function() { return notice(w) === ""; }, 4000);
    }

    // Now and then, not with every photo; and nothing goes to Immich with the same key.
    function test_sameKeyNowAndThen() {
        const w = refusedFirst({ contentSource: "random" });
        wait(500);
        const reads = DBus.SessionBus.reads;
        const requests = asked();
        wait(3200);
        const more = DBus.SessionBus.reads - reads;
        verify(more >= 1 && more <= 4, more);
        // The one more is the question itself.
        compare(asked(), requests + 1);
        compare(notice(w), refused);
    }

    // Opening it would ask for its password.
    function test_shutWalletStaysShut() {
        const w = refusedFirst({ contentSource: "random" });
        wait(500);
        DBus.SessionBus.isShut = true;
        put("key-read-only");
        const opens = DBus.SessionBus.opens;
        wait(2500);
        compare(DBus.SessionBus.opens, opens);
        compare(String(w.photos.feed.apiKey), "key");
    }

    function test_lockedNotLookedInto() {
        const w = refusedFirst({ contentSource: "random" });
        wait(500);
        DBus.SessionBus.lockScreen(true);
        const opens = DBus.SessionBus.opens;
        wait(2500);
        compare(DBus.SessionBus.opens, opens);
    }

    // A changed setting leaves the sentence where the key stays refused.
    function test_sentenceAfterAChange() {
        const w = connected({ contentSource: "random" });
        renew("key", "");
        w.photos.next();
        tryVerify(function() { return w.said.includes(refused); }, 4000);
        w.settings.slideshowInterval = 1800;
        w.settings.valueChanged("slideshowInterval");
        wait(1000);
        compare(notice(w), refused);
    }

    function notice(w) {
        const label = findChild(w.view, "notice");
        return label.visible ? label.text : "";
    }
}
