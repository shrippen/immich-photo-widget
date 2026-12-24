import QtQuick
import QtQuick.Templates as T
import QtTest
import "../../contents/ui"

// Every view used by key: Space and Enter do what a click does, arrows move within a choice.
AccessCase {
    id: test
    name: "AccessKeys"

    // The signal a click on the control emits.
    function clickSignal(control) {
        return control instanceof T.Switch ? "toggled" : "clicked";
    }

    function test_keys_data() {
        return views();
    }

    function test_keys(data) {
        const faults = [];
        let view = data.build();
        shown(view);
        const count = controls(view).length;
        for (let at = 0; at < count; at++) {
            [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].forEach(function(key) {
                let control = view ? controls(view)[at] : null;
                if (!control) {
                    drop();
                    view = data.build();
                    shown(view);
                    control = controls(view)[at];
                }
                if (!(control instanceof T.AbstractButton)) {
                    return;
                }
                const name = label(control);
                const spy = spyOn(control, clickSignal(control));
                control.forceActiveFocus(Qt.TabFocusReason);
                keyClick(key);
                const end = Date.now() + 400;
                while (spy.count === 0 && Date.now() < end) {
                    wait(20);
                }
                if (spy.count !== 1) {
                    faults.push(name + " key " + key.toString(16) + ": " + spy.count);
                }
                // What the click did may have changed the view.
                spy.destroy();
                made.splice(made.indexOf(spy), 1);
                view = null;
                drop();
            });
        }
        compare(faults.join("; "), "");
    }

    // In a settings window Enter presses “OK” unless the field takes it: the key would be lost.
    function test_enterInFields() {
        const view = connection();
        shown(view);
        const fields = controls(view).filter(function(c) { return c instanceof T.TextField; });
        fields[0].text = server;
        fields[1].text = "key";
        fields[1].forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);

        tryVerify(function() { return findChild(view, "card").visible; });
    }

    // While connecting, what was asked for stays in the fields: a key typed then would not be the
    // one that is sent, and the found address would be written beside it.
    function test_lockedWhileConnecting() {
        const view = connection();
        shown(view);
        const fields = controls(view).filter(function(c) { return c instanceof T.TextField; });
        fields[0].text = server;
        fields[1].text = "key";
        change("hold=api-keys");
        fields[1].forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);

        keyClick(Qt.Key_X);
        const typed = fields[1].text;
        verify(fields[1].activeFocus, "the focus left");
        fields[0].forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_End);
        keyClick(Qt.Key_X);
        const address = fields[0].text;
        change("");

        compare(typed, "key");
        compare(address, server);
        tryVerify(function() { return findChild(view, "card").visible; });
        verify(!fields[0].readOnly && !fields[1].readOnly, "locked after the attempt");
        verify(!keysSent().includes("keyx"));
    }

    // The keys the server got.
    function keysSent() {
        const request = new XMLHttpRequest();
        request.open("GET", server + "/api/requests?keys=1", false);
        request.send();
        return JSON.parse(request.responseText).map(function(one) { return one[1]; });
    }

    function test_listKeys_data() {
        return [{ tag: "space", key: Qt.Key_Space }, { tag: "return", key: Qt.Key_Return }];
    }

    // The list of intervals opens by key as by a click.
    function test_listKeys(data) {
        const view = photos("recent");
        shown(view);
        const box = controls(view).find(function(c) { return c instanceof T.ComboBox; });
        box.forceActiveFocus(Qt.TabFocusReason);
        keyClick(data.key);

        tryVerify(function() { return box.popup.opened; });

        // And the same key chooses and closes it again.
        keyClick(data.key);
        tryVerify(function() { return !box.popup.visible; });
    }

    // The frame tiles are one choice: the arrow keys move in it, as on the source cards.
    function test_arrows() {
        const view = page("configLook.qml", { cfg_frameStyle: "rounded" });
        shown(view);
        const tiles = controls(view).filter(function(c) { return c instanceof TopTile; });
        tiles[0].forceActiveFocus(Qt.TabFocusReason);

        keyClick(Qt.Key_Right);
        compare(view.cfg_frameStyle, tiles[1].objectName);
        verify(tiles[1].activeFocus);
        keyClick(Qt.Key_Left);
        compare(view.cfg_frameStyle, tiles[0].objectName);
        keyClick(Qt.Key_Up);
        compare(view.cfg_frameStyle, tiles[tiles.length - 1].objectName);
    }
}
