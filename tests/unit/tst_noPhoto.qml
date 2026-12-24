import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ErrorKinds.js" as Errors
import "../../contents/ui/ImmichApi.js" as API
import "../../contents/ui/PhotoStore.js" as Store

// Without a photo on screen, the widget and the large view say why or show that they are at it.
// Nothing stands in for the state of the widget here.
TestCase {
    id: test
    name: "NoPhoto"
    when: windowShown
    width: 800
    height: 400
    visible: true

    readonly property string server: "http://127.0.0.1:18283/v4"

    // As Plasmoid.configuration.
    Component {
        id: configs
        QtObject {
            property string serverUrl: ""
            property int keyRevision: 1
            property bool setupOpen: false
            property string viewMode: "slideshow"
            property int refreshInterval: 300
            property int photoCount: 30
            property string contentSource: "recent"
            property string albumId: ""
            property string personId: ""
            property bool shufflePhotos: false
            property bool useAllPhotos: false
            property var hiddenPhotos: []
            property bool showDateAndPlace: false
            property bool showPeople: false
            property string frameStyle: "none"
            property real widgetOpacity: 1
        }
    }
    Component { id: states; WidgetState {} }
    Component { id: stores; KeyStore {} }
    Component { id: slideshows; SlideshowView { intervalSeconds: 3600 } }
    Component { id: actionSets; PhotoActions {} }
    Component { id: widgets; PhotoWidget { width: 400; height: 300 } }
    Component { id: larges; LargePhoto { x: 400; width: 400; height: 300 } }

    function i18n(text) {
        const args = Array.from(arguments).slice(1);
        return (text).replace(/%(\d)/g, function(all, n) { return args[n - 1]; });
    }

    function i18np(one, many, count) {
        return (count === 1 ? one : many).replace("%1", count);
    }

    property var made: []

    function make(component, properties) {
        const object = createTemporaryObject(component, test, properties);
        made.unshift(object);
        return object;
    }

    function init() {
        DBus.SessionBus.reset();
        keep(server, "key");
    }

    // Views go first: what they look at must still be there.
    function cleanup() {
        made.forEach(function(object) {
            if (object) {
                object.destroy();
            }
        });
        made = [];
        wait(0);
        change("");
    }

    function change(query) {
        const got = { done: false };
        API._json(server, "", "change?" + query, null, function() { got.done = true; });
        tryVerify(function() { return got.done; });
    }

    function keep(address, key) {
        const got = { done: false };
        createTemporaryObject(stores, test).save(address, key, function() { got.done = true; });
        tryVerify(function() { return got.done; });
    }

    // As main.qml puts them together.
    function start(changes) {
        const settings = make(configs, Object.assign({ serverUrl: server }, changes));
        const state = make(states, { settings: settings });
        const view = make(slideshows, { feed: state.feed });
        const actions = make(actionSets, { feed: state.feed, settings: settings, view: view });
        const widget = make(widgets, { widgetState: state, actions: actions, stage: view });
        const large = make(larges, { actions: actions, feed: state.feed, widgetState: state });
        large.idleTime = 1;
        large.wake();
        return { state: state, view: view, widget: widget, large: large };
    }

    function part(view, name) {
        return findChild(view, name);
    }

    // What is seen in one view: the running indicator or the button of the message.
    function isSaid(view) {
        const busy = part(view, "busy");
        return (busy !== null && busy.visible) || part(view, "button").visible;
    }

    // Both views say something, and the large one keeps its way out.
    function check(s) {
        wait(20);
        compare(s.view.shownId, "");
        verify(isSaid(s.widget), "widget");
        verify(isSaid(s.large), "large");
        verify(!part(s.large, "sleeper").visible, "asleep");
        tryCompare(part(s.large, "closer"), "opacity", 1);
    }

    function test_starting() {
        DBus.SessionBus.isHeld = true;
        const s = start();
        tryCompare(s.state, "status", WidgetState.Status.LOADING);
        check(s);
        DBus.SessionBus.release();
    }

    function test_message_data() {
        return [
            { tag: "locked", locked: true, changes: {}, error: Errors.ErrorKind.LOCKED },
            { tag: "refused", key: "wrong", changes: {}, error: Errors.ErrorKind.KEY },
            { tag: "empty list", changes: { contentSource: "album", albumId: "bare" },
              error: Errors.ErrorKind.EMPTY },
            { tag: "all hidden", changes: { contentSource: "album", albumId: "shared",
              hiddenPhotos: ["own", "daughters"] }, error: Errors.ErrorKind.ALL_HIDDEN }
        ];
    }

    function test_message(data) {
        if (data.key) {
            keep(server, data.key);
        }
        DBus.SessionBus.isLocked = data.locked === true;
        const s = start(data.changes);
        tryCompare(s.state, "error", data.error);
        tryCompare(s.state, "status", WidgetState.Status.FAILED);
        check(s);
    }

    // Not connected yet: the setup takes the widget, see tst_main for the large view.
    function test_notConnected() {
        const s = start({ serverUrl: "" });
        tryVerify(function() { return findChild(s.widget, "steps") !== null
                                      || findChild(s.widget, "setupButton") !== null; });
    }

    function test_loading() {
        change("hold=search/metadata");
        const s = start();
        tryCompare(s.state.feed, "loading", true);
        check(s);
    }

    function test_silentServer() {
        const silent = "http://127.0.0.1:18283/silent";
        keep(silent, "key");
        const s = start({ serverUrl: silent });
        tryCompare(s.state.feed, "loading", true);
        wait(500);
        check(s);
    }

    function test_slowPhoto() {
        change("fail=late&only=assets");
        const s = start();
        tryVerify(function() { return s.state.feed.photos.length > 0; });
        check(s);
    }

    function stop() {
        made.forEach(function(object) { object.destroy(); });
        made = [];
        wait(0);
    }

    function says(s, sentence) {
        for (const view of [s.widget, s.large]) {
            tryCompare(part(view, "sentence"), "text", sentence);
        }
    }

    // A new key took the kept photos: both views say why there are none, also after a restart.
    function test_lostToNewKey() {
        const lost = "The API key was changed, so the photos kept here were removed. "
                   + "New ones come once the photo server answers.";
        const away = "The photo server does not answer. The photos come back by themselves.";
        Store.release("");
        change("fail=drop");
        // Nothing was kept yet, so nothing is lost.
        says(start(), away);
        stop();

        change("");
        const first = start();
        tryVerify(function() { return first.view.shownId !== ""; });
        // Until the photo is written.
        wait(1300);
        stop();

        Store.countNewKey(server);
        change("fail=drop");
        says(start(), lost);
        stop();
        says(start(), lost);
        stop();

        change("");
        const back = start();
        tryVerify(function() { return back.view.shownId !== ""; });
        tryCompare(back.state.feed, "lostToNewKey", false);
    }

    // The message stays while it tries again, with the indicator beside it.
    function test_tryAgain_data() {
        return [
            { tag: "button of the widget", clicked: "widget" },
            { tag: "button of the large view", clicked: "large" },
            { tag: "by itself" }
        ];
    }

    function test_tryAgain(data) {
        change("fail=503");
        const s = start();
        // Not FAILED alone: between the key and the first question it is "not connected" for a
        // moment, and a loaded machine sees that.
        tryCompare(s.state, "error", Errors.ErrorKind.SERVER);
        tryCompare(s.state, "status", WidgetState.Status.FAILED);
        check(s);

        // Held until looked at: a late answer alone is over before a loaded machine looks.
        change("hold=search/metadata");
        if (data.clicked) {
            mouseClick(part(s[data.clicked], "button"));
        } else {
            s.state.feed._retry.triggered();
        }
        tryCompare(s.state, "status", WidgetState.Status.LOADING);
        check(s);
        // By hand only the clicked view knows what it said before.
        for (const view of data.clicked ? [s[data.clicked]] : [s.widget, s.large]) {
            verify(part(view, "button").visible);
            verify(part(view, "busy").visible);
        }

        change("");
        tryVerify(function() { return s.view.shownId !== ""; });
        for (const view of [s.widget, s.large]) {
            verify(!part(view, "button").visible);
            verify(!part(view, "busy").visible);
        }
    }
}
