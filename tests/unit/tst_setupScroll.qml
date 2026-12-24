import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API

// What the setup scrolls into view by itself, in a widget too small for the whole step.
TestCase {
    id: test
    name: "SetupScroll"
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
    Component { id: views; SetupView { width: 360; height: 270 } }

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

    function item(view, name) {
        return findChild(view, name);
    }

    // Step 2, at rest.
    function atKey() {
        const settings = createTemporaryObject(configs, test);
        const view = createTemporaryObject(views, test, { settings: settings });
        item(view, "address").text = server;
        item(view, "next").clicked();
        tryCompare(view, "step", SetupView.Step.KEY);
        tryVerify(function() { return item(view, "key") !== null; });
        wait(200);
        return view;
    }

    function isSeen(view, name) {
        const port = item(view, "view");
        const thing = item(view, name);
        const top = thing.mapToItem(port, 0, 0).y;
        return top >= -0.5 && top + thing.height <= port.height + 0.5;
    }

    function scrollDown(view) {
        const port = item(view, "view");
        port.contentY = port.contentHeight - port.height;
    }

    // Unlike on the settings pages, also what a click focused.
    function test_clickedFocus() {
        const view = atKey();
        view.height = 200;
        wait(100);
        verify(!isSeen(view, "openImmich"));
        item(view, "openImmich").forceActiveFocus(Qt.MouseFocusReason);
        tryVerify(function() { return isSeen(view, "openImmich"); });
        // No margin around it: the room is small.
        const port = item(view, "view");
        const button = item(view, "openImmich");
        fuzzyCompare(button.mapToItem(port, 0, button.height).y, port.height, 0.5);
    }

    function test_resized() {
        const view = atKey();
        view.height = 600;
        item(view, "openImmich").forceActiveFocus(Qt.TabFocusReason);
        wait(100);
        view.height = 200;
        tryVerify(function() { return isSeen(view, "openImmich"); });
    }

    // The focus comes back to the field a message is about: the message stays in view.
    function test_fieldWithMessage() {
        const view = atKey();
        item(view, "key").text = "wrong";
        item(view, "next").clicked();
        tryVerify(function() { return item(view, "problem").visible; });
        wait(200);
        item(view, "openImmich").forceActiveFocus(Qt.TabFocusReason);
        wait(100);
        scrollDown(view);
        verify(!isSeen(view, "problem"));
        item(view, "key").forceActiveFocus(Qt.TabFocusReason);
        tryVerify(function() { return isSeen(view, "problem"); });
    }

    // Another sentence in a message already there is scrolled to as well.
    function test_newWords() {
        const view = atKey();
        item(view, "key").text = "wrong";
        item(view, "next").clicked();
        tryVerify(function() { return item(view, "problem").visible; });
        wait(200);
        item(view, "openImmich").forceActiveFocus(Qt.TabFocusReason);
        wait(100);
        scrollDown(view);
        verify(!isSeen(view, "problem"));
        view._problem = "Something else is wrong now.";
        tryVerify(function() { return isSeen(view, "problem"); });
    }
}
