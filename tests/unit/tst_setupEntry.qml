import QtQuick
import QtTest
import org.kde.plasma.workspace.dbus as DBus

// When a widget is being set up, and what a small one shows meanwhile.
SetupCase {
    id: test
    name: "SetupEntry"

    function test_settingUp_data() {
        return [
            { tag: "new", url: "", revision: 0, open: false, isSettingUp: true },
            { tag: "no address", url: "", revision: 2, open: false, isSettingUp: true },
            { tag: "never connected", url: "nas", revision: 0, open: false, isSettingUp: true },
            { tag: "not done", url: server, revision: 1, open: true, isSettingUp: true },
            { tag: "connected", url: server, revision: 1, open: false, isSettingUp: false },
            { tag: "server away", url: "http://127.0.0.1:1", revision: 1, open: false, isSettingUp: false },
            { tag: "key refused", url: server, revision: 1, open: false, isSettingUp: false, key: "typo" },
            { tag: "locked", url: server, revision: 1, open: false, isSettingUp: false, locked: true }
        ];
    }

    function test_settingUp(data) {
        if (data.key) {
            store(data.key, data.url);
        }
        DBus.SessionBus.isLocked = data.locked === true;
        const settings = createTemporaryObject(configs, test, {
            serverUrl: data.url, keyRevision: data.revision, setupOpen: data.open
        });
        const state = createTemporaryObject(states, test, { settings: settings });
        wait(100);
        compare(state.settingUp, data.isSettingUp);
    }

    function test_small() {
        const settings = createTemporaryObject(configs, test);
        const entry = createTemporaryObject(entries, test, { settings: settings, width: 150, height: 120 });
        const button = findChild(entry, "setupButton");
        verify(button.visible);
        compare(button.text, "Set up photos");
        verify(findChild(entry, "steps") === null);

        const popup = findChild(entry, "setupWindow") || entry.data.find(function(o) {
            return o.objectName === "setupWindow";
        });
        verify(!popup.visible);
        button.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        tryCompare(popup, "visible", true);
        tryVerify(function() { return findChild(popup.contentItem, "address") !== null; });
        popup.close();
    }

    // The words of the button wrap, or leave the icon alone; they are never cut.
    function test_smallWords_data() {
        return [
            { tag: "narrow", width: 90, height: 120, shown: true },
            { tag: "tiny", width: 40, height: 40, shown: false }
        ];
    }

    function test_smallWords(data) {
        const settings = createTemporaryObject(configs, test);
        const entry = createTemporaryObject(entries, test,
                                            { settings: settings, width: data.width, height: data.height });
        const words = findChild(entry, "setupWords");
        tryCompare(words, "visible", data.shown);
        if (data.shown) {
            verify(words.lineCount > 1);
            verify(!words.truncated);
            verify(words.contentWidth <= words.width);
        }
        entry.destroy();
        wait(0);
    }

    function test_roomEnough() {
        const settings = createTemporaryObject(configs, test);
        const entry = createTemporaryObject(entries, test, { settings: settings, width: 360, height: 270 });
        verify(!findChild(entry, "setupButton").visible);
        verify(findChild(entry, "address") !== null);

        // Before its settings, which the test drops first.
        entry.destroy();
        wait(0);
    }
}
