import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API
import "../../contents/ui/PhotoSource.js" as Source

// Base of the tests of the setup: opens it and walks through its steps.
TestCase {
    id: test
    when: windowShown
    width: 600
    height: 700
    visible: true

    readonly property string host: "127.0.0.1:18283/v4"
    readonly property string server: "http://127.0.0.1:18283/v4"

    readonly property Component configs: Component {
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
            property int photoCount: 5
            property bool useAllPhotos: false
            property bool shufflePhotos: false
            property string viewMode: "slideshow"
            property int refreshInterval: 300
            property var hiddenPhotos: []
        }
    }

    Component { id: stores; KeyStore {} }
    Component { id: views; SetupView { width: 360; height: 300 } }
    readonly property Component entries: Component { SetupEntry {} }
    readonly property Component states: Component { WidgetState {} }

    // A list which already has its photos and tells nothing more.
    readonly property Component quietFeeds: Component {
        QtObject {
            property int firstRetry: 50
            property int longestRetry: 200
            property bool loading: false
            property string error: ""
        }
    }

    function init() {
        DBus.SessionBus.reset();
        change("");
    }

    function cleanupTestCase() {
        change("");
    }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return text.replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        return (count === 1 ? one : many).replace("%1", count);
    }

    function change(query) {
        const got = { done: false };
        API._json(server, "", "change?" + query, null, function() { got.done = true; });
        tryVerify(function() { return got.done; });
    }

    function stored(address = server) {
        const got = { key: null };
        createTemporaryObject(stores, test).load(address, function(ok, key) { got.key = key; });
        tryVerify(function() { return got.key !== null; });
        return got.key;
    }

    function store(key, address = server) {
        const got = { ok: null };
        createTemporaryObject(stores, test).save(address, key, function(ok) { got.ok = ok; });
        tryVerify(function() { return got.ok; });
    }

    function open(changes) {
        const settings = createTemporaryObject(configs, test, changes || {});
        const view = createTemporaryObject(views, test, { settings: settings });
        return { view: view, settings: settings };
    }

    function item(s, name) {
        return findChild(s.view, name);
    }

    function heading(s) {
        return item(s, "stepHeading").text;
    }

    function problem(s) {
        const label = item(s, "problem");
        return label.visible ? label.text : "";
    }

    // What stands beside the locked "Done"
    function waitsFor(s) {
        return item(s, "waitsFor").text;
    }

    function next(s) {
        const button = item(s, "next");
        tryVerify(function() { return button.enabled; });
        button.clicked();
    }

    function back(s) {
        item(s, "back").clicked();
    }

    function reach(s, step) {
        tryCompare(s.view, "step", step);
    }

    function toKey(s, address = server) {
        item(s, "address").text = address;
        next(s);
        reach(s, SetupView.Step.KEY);
    }

    function toPhotos(s, key = "key") {
        toKey(s);
        item(s, "key").text = key;
        next(s);
        reach(s, SetupView.Step.PHOTOS);
    }

    function card(s, kind) {
        return findChild(s.view, kind);
    }

    // Cards add up: chooses this one and takes the others out.
    function only(s, kind) {
        if (!card(s, kind).isChosen) {
            card(s, kind).clicked();
        }
        for (const source of Source.SOURCES) {
            if (source.kind !== kind && card(s, source.kind).isChosen) {
                card(s, source.kind).clicked();
            }
        }
    }
}
