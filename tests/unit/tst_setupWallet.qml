import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API

// A key that is in the wallet already, stored by another part, need not be typed again.
TestCase {
    id: test
    name: "SetupWallet"
    when: windowShown
    width: 600
    height: 700
    visible: true

    readonly property string server: "http://127.0.0.1:18283/v4"

    Component {
        id: configs
        QtObject {
            property string serverUrl: ""
            property int keyRevision: 0
            property bool setupOpen: false
            property string contentSource: "recent"
            property string albumId: ""
            property var albumName: []
            property string personId: ""
            property var personName: []
            property string themes: ""
            property string themeWord: ""
            property string period: "all"
            property bool inSeason: false
        }
    }
    Component { id: stores; KeyStore {} }
    Component { id: views; SetupView { width: 360; height: 400 } }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        return (count === 1 ? one : many).replace("%1", count);
    }

    function init() {
        DBus.SessionBus.reset();
        const got = { done: false };
        API._json(server, "", "change?", null, function() { got.done = true; });
        tryVerify(function() { return got.done; });
    }

    function store() {
        const got = { ok: null };
        createTemporaryObject(stores, test).save(server, "key", function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
    }

    function atKey(walletKey) {
        const settings = createTemporaryObject(configs, test);
        const view = createTemporaryObject(views, test, { settings: settings, walletKey: walletKey });
        findChild(view, "address").text = server;
        findChild(view, "next").clicked();
        tryCompare(view, "step", SetupView.Step.KEY);
        return { view: view, settings: settings };
    }

    function test_offered() {
        store();
        const s = atKey(SetupView.WalletKey.OFFERED);
        const next = findChild(s.view, "next");
        tryVerify(function() { return next.enabled; });
        compare(s.settings.serverUrl, "");

        next.clicked();
        tryCompare(s.view, "step", SetupView.Step.PHOTOS);
        compare(s.settings.serverUrl, server);
        compare(s.settings.keyRevision, 1);
    }

    function test_notOffered_data() {
        return [
            { tag: "the widget's setup", stored: true, walletKey: SetupView.WalletKey.IGNORED },
            { tag: "nothing in the wallet", stored: false, walletKey: SetupView.WalletKey.OFFERED }
        ];
    }

    function test_notOffered(data) {
        if (data.stored) {
            store();
        }
        const s = atKey(data.walletKey);
        wait(300);
        verify(!findChild(s.view, "next").enabled);
    }

    function atStart(shared) {
        const settings = createTemporaryObject(configs, test);
        const view = createTemporaryObject(views, test, {
            settings: settings, walletKey: SetupView.WalletKey.OFFERED, picks: SetupView.Picks.AT_ONCE, shared: shared
        });
        return { view: view, settings: settings };
    }

    readonly property var widgets: ({
        serverUrl: server, contentSource: "people", albumId: "", albumName: [], personId: "p1",
        personName: ["Lina"], themes: "", themeWord: "", period: "year", inSeason: true
    })

    // One click instead of three steps (QA round 2, Q2-08).
    function test_shared() {
        store();
        const s = atStart(widgets);
        const share = findChild(s.view, "share");
        verify(share.visible);
        share.clicked();
        tryCompare(s.settings, "keyRevision", 1);
        compare(s.settings.setupOpen, false);
        compare(s.settings.serverUrl, server);
        compare(s.settings.contentSource, "people");
        compare(s.settings.personId, "p1");
        compare(s.settings.personName, ["Lina"]);
        compare(s.settings.period, "year");
        compare(s.settings.inSeason, true);
    }

    function test_notShared() {
        verify(!findChild(atStart(null).view, "share").visible);
    }

    // The key is gone from the wallet: on with step 2, nothing taken over yet.
    function test_sharedWithoutKey() {
        const s = atStart(widgets);
        findChild(s.view, "share").clicked();
        tryCompare(s.view, "step", SetupView.Step.KEY);
        verify(findChild(s.view, "problem").text.includes("No key is stored"), findChild(s.view, "problem").text);
        compare(s.settings.serverUrl, "");
        compare(s.settings.contentSource, "recent");

        // With a new key the photos are those of the widget, to be seen in step 3.
        findChild(s.view, "key").text = "key";
        s.view.next();
        tryCompare(s.view, "step", SetupView.Step.PHOTOS);
        compare(s.settings.contentSource, "people");
        compare(s.settings.period, "year");
        s.view.next();
        tryCompare(s.settings, "setupOpen", false);
        compare(s.settings.personId, "p1");
        compare(s.settings.serverUrl, server);
    }

    // Back and on with the same address: still the photos of the widget.
    function test_sharedBackAndOn() {
        const s = atStart(widgets);
        findChild(s.view, "share").clicked();
        tryCompare(s.view, "step", SetupView.Step.KEY);
        s.view.back();
        s.view.next();
        tryCompare(s.view, "step", SetupView.Step.KEY);
        findChild(s.view, "key").text = "key";
        s.view.next();
        tryCompare(s.view, "step", SetupView.Step.PHOTOS);
        compare(s.settings.personId, "p1");
    }

    // Another server typed instead: its photos are chosen anew.
    function test_sharedThenOther() {
        const s = atStart(widgets);
        findChild(s.view, "share").clicked();
        tryCompare(s.view, "step", SetupView.Step.KEY);
        s.view.back();
        findChild(s.view, "address").text = server.replace("v4", "v3");
        s.view.next();
        tryCompare(s.view, "step", SetupView.Step.KEY);
        findChild(s.view, "key").text = "key";
        s.view.next();
        tryCompare(s.view, "step", SetupView.Step.PHOTOS);
        compare(s.settings.contentSource, "recent");
        compare(s.settings.personId, "");
    }

    // The server is away: said at the address, which is filled in.
    function test_sharedAway() {
        const gone = Object.assign({}, widgets, { serverUrl: "http://127.0.0.1:9" });
        const got = { ok: null };
        createTemporaryObject(stores, test).save(gone.serverUrl, "key", function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
        const s = atStart(gone);
        findChild(s.view, "share").clicked();
        tryVerify(function() { return findChild(s.view, "problem").visible; });
        compare(s.view.step, SetupView.Step.ADDRESS);
        compare(findChild(s.view, "address").text, gone.serverUrl);
        compare(s.settings.serverUrl, "");
    }

    // Opening would bring up KWallet's own windows before anybody has typed a key.
    function test_nothingThereIsNotOpened() {
        DBus.SessionBus.holdAt = "open";
        atKey(SetupView.WalletKey.OFFERED);
        wait(300);
        compare(DBus.SessionBus.held.length, 0);
    }
}
