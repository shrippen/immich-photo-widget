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
        FocusScope {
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

    function test_nextPressed_data() {
        return [
            { tag: "address, click", step: SetupView.Step.ADDRESS, isClick: true },
            { tag: "address, space", step: SetupView.Step.ADDRESS, isClick: false },
            { tag: "key, click", step: SetupView.Step.KEY, isClick: true },
            { tag: "key, space", step: SetupView.Step.KEY, isClick: false }
        ];
    }

    // "Next" locks while its answer is on the way: the keyboard stays in the setup, and no field
    // that shows what is typed gets it.
    function test_nextPressed(data) {
        let desktop = null;
        if (data.step === SetupView.Step.KEY) {
            desktop = atKey();
            item(desktop, "key").text = "typo";
        } else {
            desktop = createTemporaryObject(desktops, test);
            item(desktop, "address").text = server;
        }
        change(data.step === SetupView.Step.KEY ? "hold=api-keys" : "hold=server/ping");
        const button = item(desktop, "next");
        tryVerify(function() { return button.enabled; });
        outside = [];

        if (data.isClick) {
            mouseClick(button);
        } else {
            button.forceActiveFocus(Qt.TabFocusReason);
            keyClick(Qt.Key_Space);
        }
        tryVerify(function() { return !button.enabled; });

        typeKey();
        compare(outside, []);
        const address = item(desktop, "address");
        if (address) {
            compare(address.text, server);
            verify(!address.activeFocus);
        }

        change("");
        tryCompare(desktop.view, "_isBusy", false);
        wait(50);
        outside = [];
        keyClick("z");
        compare(outside, []);
        if (item(desktop, "address")) {
            compare(item(desktop, "address").text, server);
        }
    }

    // “Done” locks while it has the keyboard, e.g. when a choice is taken back.
    function test_doneLocks() {
        const desktop = atKey();
        keyClick(Qt.Key_Return);
        tryCompare(desktop.view, "step", SetupView.Step.PHOTOS);
        const done = item(desktop, "next");
        tryVerify(function() { return done.enabled; });
        done.forceActiveFocus(Qt.TabFocusReason);

        desktop.settings.contentSource = "album";
        verify(!done.enabled);
        outside = [];
        typeKey();
        compare(outside, []);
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
