import QtQuick
import QtQuick.Templates as T
import QtTest
import org.kde.plasma.workspace.dbus as DBus
import "../../contents/ui"

// Enter and Escape on a settings page, in a window as Plasma's AppletConfiguration.qml: there a
// Return nobody takes presses "OK", which closes it.
AccessCase {
    id: test
    name: "SettingsKeys"

    property int oks: 0
    property int cancels: 0

    Component {
        id: windows
        // A scope: the focus of an item that locks or goes away falls back to the window.
        FocusScope {
            width: 600
            height: 500
            Keys.onReturnPressed: test.oks++
            Keys.onEnterPressed: test.oks++
            Keys.onEscapePressed: test.cancels++
        }
    }

    function init() {
        DBus.SessionBus.reset();
        oks = 0;
        cancels = 0;
    }

    function inWindow(file, properties) {
        const view = page(file, properties, make(windows));
        shown(view);
        return view;
    }

    function button(view, text) {
        return controls(view).find(function(c) { return c.text === text; });
    }

    function fields(view) {
        return controls(view).filter(function(c) { return c instanceof T.TextField; });
    }

    // Filled in, the keyboard on "Connect".
    function atConnect(address, key) {
        const view = inWindow("configConnection.qml");
        fields(view)[0].text = address;
        fields(view)[1].text = key;
        button(view, "Connect").forceActiveFocus(Qt.TabFocusReason);
        return view;
    }

    function focused(view) {
        return view.Window.activeFocusItem;
    }

    // The button locks while connecting: a second Enter must not fall through to the window.
    function test_enterTwice() {
        const view = atConnect(server, "key");
        const key = fields(view)[1];
        change("hold=api-keys");

        keyClick(Qt.Key_Return);
        // The click follows the key after a moment.
        tryVerify(function() { return key.readOnly; });
        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_Enter);
        compare(oks, 0);
        compare(focused(view), key);

        change("");
        const card = findChild(view, "card");
        tryVerify(function() { return card.visible; });
        // The form is gone: the focus stays on the page.
        wait(50);
        keyClick(Qt.Key_Return);
        compare(oks, 0);
    }

    function test_afterFailure_data() {
        return [
            { tag: "wrong key", address: server, key: "typo", field: 1 },
            { tag: "no server", address: "http://127.0.0.1:18283/nothing", key: "key", field: 0 }
        ];
    }

    // The focus is where the next try starts.
    function test_afterFailure(data) {
        const view = atConnect(data.address, data.key);
        keyClick(Qt.Key_Return);

        tryVerify(function() { return !fields(view)[0].readOnly; });
        tryVerify(function() { return focused(view) === fields(view)[data.field]; });
        compare(oks, 0);
    }

    // Buttons that go away with their press.
    function test_goneButton_data() {
        return [{ tag: "cancel", press: "Cancel" }, { tag: "check again", press: "Check again" }];
    }

    function test_goneButton(data) {
        storeKey();
        if (data.press === "Check again") {
            change("fail=503");
        }
        const view = inWindow("configConnection.qml", { cfg_serverUrl: server, cfg_keyRevision: 1 });
        if (data.press === "Cancel") {
            tryVerify(function() { return button(view, "Change") !== undefined; });
            button(view, "Change").clicked();
        }
        tryVerify(function() { return button(view, data.press) !== undefined; });
        const gone = button(view, data.press);
        gone.forceActiveFocus(Qt.TabFocusReason);

        // Answered from now on, so that "Check again" has nothing left to offer.
        change("");
        keyClick(Qt.Key_Return);
        tryVerify(function() { return !gone.visible; });
        wait(50);
        keyClick(Qt.Key_Return);
        compare(oks, 0);
    }

    function test_searchField() {
        storeKey();
        change("albums=20");
        const view = inWindow("configPhotos.qml",
            { cfg_serverUrl: server, cfg_keyRevision: 1, cfg_contentSource: "album" });
        tryVerify(function() { return find(view, isTile); });
        fields(view)[0].forceActiveFocus(Qt.TabFocusReason);

        keyClick(Qt.Key_Return);
        keyClick(Qt.Key_Enter);
        compare(oks, 0);
    }

    // Escape stays the window's, from a field too.
    function test_escape() {
        const view = inWindow("configConnection.qml");
        fields(view)[0].forceActiveFocus(Qt.TabFocusReason);

        keyClick(Qt.Key_Escape);
        compare(cancels, 1);
    }
}
