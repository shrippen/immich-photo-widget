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
            { tag: "wrong key", address: server, key: "typo" },
            { tag: "no server", address: "http://127.0.0.1:18283/nothing", key: "key" }
        ];
    }

    // The focus stays at the key: it never moves by itself into a field that shows what is typed.
    function test_afterFailure(data) {
        const view = atConnect(data.address, data.key);
        keyClick(Qt.Key_Return);

        tryVerify(function() { return view._status !== "" && !view._isConnecting; });
        wait(50);
        verify(focused(view) === fields(view)[1], "focus left the key");
        compare(oks, 0);
    }

    function requests() {
        const request = new XMLHttpRequest();
        request.open("GET", server + "/api/requests", false);
        request.send();
        // Not the asking for this list.
        return JSON.parse(request.responseText).filter(function(path) {
            return !path.endsWith("/api/requests");
        });
    }

    function type(text) {
        for (const letter of text) {
            keyClick(letter);
        }
    }

    // A key pasted while the address turns out wrong must not land in the address, from where
    // Enter would send it in the URL.
    function test_keyNeverInAddress() {
        const nowhere = "http://127.0.0.1:18283/nothing";
        const view = atConnect(nowhere, "key");
        const address = fields(view)[0];
        change("hold=server/ping");

        keyClick(Qt.Key_Return);
        tryVerify(function() { return address.readOnly; });
        type("secretpart");
        change("");
        tryVerify(function() { return !address.readOnly; });
        wait(50);
        type("secretpart");
        keyClick(Qt.Key_Return);
        tryVerify(function() { return !address.readOnly; });
        wait(100);

        compare(address.text, nowhere);
        compare(requests().filter(function(path) { return path.includes("secretpart"); }), []);
    }

    // Connected, the form is gone: nothing there may keep the keyboard or act on it, and no quick
    // or held Enter may press “Change”.
    function test_afterSuccess() {
        const view = atConnect(server, "key");
        const key = fields(view)[1];
        key.forceActiveFocus(Qt.TabFocusReason);
        const card = findChild(view, "card");

        keyClick(Qt.Key_Return);
        tryVerify(function() { return card.visible; });
        wait(50);
        verify(focused(view) === card, "focus is not on the card");

        keyClick(Qt.Key_Return);
        keyPress(Qt.Key_Return);
        keyRelease(Qt.Key_Return);
        keyClick(Qt.Key_Space);
        wait(100);
        verify(card.visible);
        compare(oks, 0);

        keyClick(Qt.Key_Tab);
        verify(focused(view) === button(view, "Change"), "Tab does not lead to “Change”");
    }

    function test_hiddenFields() {
        const view = atConnect(server, "key");
        const card = findChild(view, "card");
        const key = fields(view)[1];
        keyClick(Qt.Key_Return);
        tryVerify(function() { return card.visible; });
        wait(100);
        const before = requests().length;

        key.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        type("typo");
        keyClick(Qt.Key_Return);
        wait(200);
        compare(requests().length, before);
        verify(card.visible);
        compare(oks, 0);
    }

    function test_successElsewhere() {
        const view = atConnect(server, "key");
        const elsewhere = button(view, "How to get the key");
        change("hold=api-keys");
        keyClick(Qt.Key_Return);
        tryVerify(function() { return fields(view)[0].readOnly; });
        elsewhere.forceActiveFocus(Qt.TabFocusReason);

        change("");
        tryVerify(function() { return findChild(view, "card").visible; });
        wait(50);
        verify(focused(view) === elsewhere);
    }

    function test_cancel() {
        storeKey();
        const view = inWindow("configConnection.qml", { cfg_serverUrl: server, cfg_keyRevision: 1 });
        tryVerify(function() { return button(view, "Change") !== undefined; });
        button(view, "Change").clicked();
        button(view, "Cancel").forceActiveFocus(Qt.TabFocusReason);

        keyClick(Qt.Key_Return);
        const card = findChild(view, "card");
        tryVerify(function() { return card.visible; });
        wait(50);
        verify(focused(view) === card, "focus is not on the card");
    }

    // The other way round: “Check again” finds the key refused, and the card makes way for the
    // fields. The keyboard must not stay on the unseen button, which Space would press again.
    function test_cardGoes() {
        storeKey("typo");
        change("fail=503");
        const view = inWindow("configConnection.qml", { cfg_serverUrl: server, cfg_keyRevision: 1 });
        tryVerify(function() { return button(view, "Check again") !== undefined; });
        button(view, "Check again").forceActiveFocus(Qt.TabFocusReason);
        const card = findChild(view, "card");

        change("");
        keyClick(Qt.Key_Return);
        tryVerify(function() { return !card.visible; });
        wait(100);
        verify(focused(view) === fields(view)[1], "focus is not on the key");

        const before = requests().length;
        keyClick(Qt.Key_Space);
        wait(200);
        compare(requests().length, before);
        verify(!card.visible);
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
