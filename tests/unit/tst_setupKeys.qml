import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"
import "../../contents/ui/ImmichApi.js" as API

// What is typed into the setup stays in it. A key that leaves the widget opens the desktop's
// search, which shows it.
TestCase {
    id: test
    name: "SetupKeys"
    when: windowShown
    width: 600
    height: 700
    visible: true

    readonly property string server: "http://127.0.0.1:18283/v4"
    // What reached the desktop, without the modifiers on their own
    property var outside: []
    readonly property var modifiers: [Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_Meta]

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
    Component {
        id: desktops
        Item {
            width: 360
            height: 300
            property alias view: setup
            property alias settings: setup.settings
            Keys.onPressed: function(event) {
                if (!test.modifiers.includes(event.key)) {
                    test.outside = test.outside.concat([event.key]);
                }
            }
            SetupView {
                id: setup
                anchors.fill: parent
                settings: configs.createObject(setup)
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

    function init() {
        DBus.SessionBus.reset();
        change("");
        outside = [];
    }

    function cleanupTestCase() {
        change("");
    }

    function item(desktop, name) {
        return findChild(desktop, name);
    }

    function atKey() {
        const desktop = createTemporaryObject(desktops, test);
        item(desktop, "address").text = server;
        keyClick(Qt.Key_Return);
        tryCompare(desktop.view, "step", SetupView.Step.KEY);
        tryVerify(function() { return item(desktop, "key") && item(desktop, "key").activeFocus; });
        item(desktop, "key").text = "key";
        outside = [];
        return desktop;
    }

    // As a key is typed, pasted or mistyped.
    function typeKey() {
        for (const letter of "aZ3_- ") {
            keyClick(letter);
        }
        keyClick(Qt.Key_Backspace);
        keyClick(Qt.Key_V, Qt.ControlModifier);
        keyClick(Qt.Key_Insert, Qt.ShiftModifier);
        keyClick(Qt.Key_Return);
    }

    // The field is locked while the key is checked.
    function test_whileChecking() {
        const desktop = atKey();
        change("hold=api-keys");
        keyClick(Qt.Key_Return);
        tryVerify(function() { return item(desktop, "key").readOnly; });
        outside = [];

        typeKey();
        compare(outside, []);
        compare(item(desktop, "key").text, "key");
        change("");
    }

    // After the step back by itself no field has the keyboard.
    function test_sentBack() {
        const desktop = atKey();
        change("redirect=http://localhost:18283");
        keyClick(Qt.Key_Return);
        tryCompare(desktop.view, "step", SetupView.Step.ADDRESS);
        wait(50);
        outside = [];

        typeKey();
        compare(outside, []);
        compare(item(desktop, "address").text, server);
    }

    // What is not text stays the desktop's: the way out and its shortcuts.
    function test_shortcutsLeave() {
        const desktop = atKey();
        change("redirect=http://localhost:18283");
        keyClick(Qt.Key_Return);
        tryCompare(desktop.view, "step", SetupView.Step.ADDRESS);
        wait(50);
        outside = [];

        keyClick(Qt.Key_Escape);
        keyClick(Qt.Key_K, Qt.ControlModifier);
        keyClick(Qt.Key_X, Qt.AltModifier);
        keyClick(Qt.Key_X, Qt.MetaModifier);
        compare(outside, [Qt.Key_Escape, Qt.Key_K, Qt.Key_X, Qt.Key_X]);

        keyClick(Qt.Key_Tab);
        verify(item(desktop, "address").activeFocus);
        keyClick(Qt.Key_Backtab);
        verify(!item(desktop, "address").activeFocus);
    }
}
