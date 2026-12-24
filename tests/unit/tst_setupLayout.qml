import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API

// The setup in small widgets: what shows, and where it is drawn.
TestCase {
    id: test
    name: "SetupLayout"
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
            property int photoCount: 5
            property bool useAllPhotos: false
            property bool shufflePhotos: false
            property string viewMode: "slideshow"
            property int refreshInterval: 300
            property var hiddenPhotos: []
        }
    }
    Component { id: views; SetupView { width: 360; height: 300 } }
    // A tile below the lower edge of a clipping item.
    Component {
        id: clipped
        Rectangle {
            width: 100
            height: 100
            color: "white"
            Item {
                width: 100
                height: 50
                clip: true
                TopTile { x: 10; y: 60; width: 80; height: 30; checked: true }
            }
        }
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

    function open(changes) {
        const settings = createTemporaryObject(configs, test, changes || {});
        const view = createTemporaryObject(views, test, { settings: settings });
        return { view: view, settings: settings };
    }

    function item(s, name) {
        return findChild(s.view, name);
    }

    function problem(s) {
        const label = item(s, "problem");
        return label.visible ? label.text : "";
    }

    function next(s) {
        const button = item(s, "next");
        tryVerify(function() { return button.enabled; });
        button.clicked();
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

    function init() {
        DBus.SessionBus.reset();
        change("");
    }

    function cleanupTestCase() {
        change("");
    }

    // Wholly inside the part of the step that shows.
    function isSeen(s, name) {
        const view = item(s, "view");
        const thing = item(s, name);
        const top = thing.mapToItem(view, 0, 0).y;
        return thing.visible && top >= -0.5 && top + thing.height <= view.height + 0.5;
    }

    function sized(width, height) {
        const s = open();
        s.view.width = width;
        s.view.height = height;
        return s;
    }

    function sizes() {
        return [
            { tag: "360x270", width: 360, height: 270 },
            { tag: "360x300", width: 360, height: 300 },
            { tag: "480x400", width: 480, height: 400 }
        ];
    }

    function test_beginsAtTop_data() {
        return sizes();
    }

    // The sentence that says what to do and the field to do it in, both, at every step.
    function test_beginsAtTop(data) {
        const s = sized(data.width, data.height);
        item(s, "address").text = server;
        keyClick(Qt.Key_Return);
        reach(s, SetupView.Step.KEY);
        wait(200);
        verify(item(s, "plainNote").visible);
        compare(item(s, "view").contentY, 0);
        verify(isSeen(s, "stepHeading"));
        verify(isSeen(s, "key"));
    }

    function test_beginsAtOnce_data() {
        return sizes();
    }

    // As where the step is there before the first layout, e.g. in a widget that just opened.
    function test_beginsAtOnce(data) {
        const settings = createTemporaryObject(configs, test);
        const view = createTemporaryObject(views, test, { settings: settings, width: 0, height: 0 });
        const s = { view: view, settings: settings };
        s.view._server = server;
        s.view.step = SetupView.Step.KEY;
        wait(50);
        s.view.width = data.width;
        s.view.height = data.height;
        wait(200);
        compare(item(s, "view").contentY, 0);
        verify(isSeen(s, "stepHeading"));
        verify(isSeen(s, "key"));
    }

    function test_problemShown_data() {
        return sizes();
    }

    // Read further down, then "Next": the message comes into view, with the field if both fit.
    function test_problemShown(data) {
        const s = sized(data.width, data.height);
        toKey(s);
        wait(200);
        const view = item(s, "view");
        item(s, "key").text = "wrong";
        view.contentY = view.contentHeight - view.height;
        next(s);
        tryVerify(function() { return problem(s) !== ""; });
        tryVerify(function() { return isSeen(s, "problem"); });
        const top = item(s, "problem").mapToItem(view, 0, 0).y;
        const low = item(s, "key").mapToItem(view, 0, item(s, "key").height).y;
        if (low - top <= view.height) {
            verify(isSeen(s, "key"));
        }
    }

    // Two cards beside each other from 480 px, and nothing of them cut off.
    function test_cardColumns() {
        const s = sized(480, 400);
        toPhotos(s);
        wait(200);
        const first = card(s, "recent");
        const second = card(s, "favorites");
        compare(second.y, first.y);
        verify(second.x > first.x);

        ["recent", "favorites", "random", "album", "people"].forEach(function(kind) {
            verify(!isCut(card(s, kind)), kind);
        });
    }

    function isCut(item) {
        return item.truncated === true || Array.from(item.children).some(isCut);
    }

    // Nothing of a card may be drawn outside the part that scrolls.
    function test_tileStaysInside() {
        const box = createTemporaryObject(clipped, test);
        waitForRendering(box);
        const picture = grabImage(box);
        for (let y = 51; y < 100; y++) {
            verify(Qt.colorEqual(picture.pixel(10, y), "white"), "left edge at " + y);
            verify(Qt.colorEqual(picture.pixel(50, y), "white"), "middle at " + y);
        }
    }

    // Narrower tiles are lower: the step must not take the scroll bar's room only while it
    // needs it, or it would be too high, then low enough, for ever.
    function test_stepKeepsItsWidth() {
        change("albums=30");
        const s = open({ contentSource: "album" });
        toPhotos(s);
        s.view.height = 1200;
        card(s, "album").clicked();
        const view = item(s, "view");
        const page = item(s, "page");
        // Until the albums are there.
        tryVerify(function() { return view.contentHeight > 600; });
        wait(100);

        // Around the height at which the step just fits.
        const fitting = s.view.height - view.height + view.contentHeight;
        let changes = 0;
        page.widthChanged.connect(function() {
            // Stops the circle, which would not end.
            if (++changes > 20) {
                s.view.width = 1000;
            }
        });
        for (let height = fitting - 16; height <= fitting + 4; height += 2) {
            s.view.height = height;
            wait(10);
        }
        verify(changes <= 20, "the step goes on changing its width");
    }
}
