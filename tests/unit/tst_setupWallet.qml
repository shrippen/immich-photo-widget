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

    // Opening would bring up KWallet's own windows before anybody has typed a key.
    function test_nothingThereIsNotOpened() {
        DBus.SessionBus.holdAt = "open";
        atKey(SetupView.WalletKey.OFFERED);
        wait(300);
        compare(DBus.SessionBus.held.length, 0);
    }
}
